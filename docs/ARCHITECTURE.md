# Watad architecture

This document describes the backend the Flutter app depends on. It was written from the live Supabase project (21 tables, 32 RPC functions, 20 views, 4 storage buckets, 1 Edge Function) on 2026-10-06, updated for migrations `56`–`58` (client identity: 22 tables, 33 RPC functions, 21 views) on 2026-10-14, and for the `geocode` Edge Function (2 Edge Functions) on 2026-10-19. If the database changes, update this file in the same PR.

How the Flutter app itself is organised (folders, layers, BLoC, naming) is in [`APP_ARCHITECTURE.md`](APP_ARCHITECTURE.md). This file is the contract between that app and the backend.

## 1. Big picture

```
┌─────────────┐   anon key + user JWT    ┌──────────────────────────────────┐
│ Flutter app │ ───────────────────────► │ Supabase                         │
│ (BLoC)      │ ◄─────────────────────── │ Auth · Postgres (RLS) · Storage  │
└─────────────┘   views (read) / RPC     │ pg_net · pg_cron · Vault         │
                                         └─────────────────┬────────────────┘
                                                           │ x-sync-secret
                                                           ▼
                                         ┌──────────────────────────────────┐
                                         │ Edge Function: blockchain-sync   │
                                         └─────────────────┬────────────────┘
                                                           │ Bearer key, X-Org: platform
                                                           ▼
                                         ┌──────────────────────────────────┐
                                         │ Fabric REST API → Hyperledger    │
                                         │ Fabric network                   │
                                         └──────────────────────────────────┘
```

- The app only ever talks to Supabase.
- Postgres is the source of truth. The blockchain holds a verified copy of **agreed projects only**.
- Supabase region: `ap-northeast-1`. Postgres 17.

## 2. Users and roles

- `users` has one row per auth user (created by a trigger at sign-up). `users.role` is only `user` or `admin` (staff permissions). It is changed only by `admin_set_user_role()`.
- There is no "client" or "contractor" role column.
  - **Owner:** any user who creates a project (`projects.owner_id`).
  - **Contractor / taker:** a user with a row in `businesses`. The business must be `verified` to be trusted. `projects.taker_id` points to `businesses.user_id`.
- `businesses.verification_status`: `unverified → pending → verified | rejected | suspended`. Only admins change it (`admin_set_business_verification()`); the business asks with `request_business_verification()` after uploading `business_documents`.
- A client's ID/iqama number and phone are in `user_identity` (one row per user, owner-only). The app writes them once, after email OTP verification, with `complete_client_profile()`, and reads them back through `v_my_identity`. A signed-in user with no `user_identity` row has not finished sign-up. The row is deleted when the account is closed.
- Suspensions are tracked in `user_suspensions` (at most one open row per user) via `admin_set_user_suspension()`.
- In the app these map to the role folders: owner → `client/`, contractor / taker → `contractor/`, `users.role = 'admin'` → `admin/` (see `APP_ARCHITECTURE.md` §3). `v_my_projects.my_role` says which side the signed-in user is on for each project: `owner` or `taker`.

## 3. Tables by domain

Legend: **RW** = the app may insert/update the signed-in user's own rows (RLS enforced). **RO** = read-only for the app, changed only by RPCs/triggers/webhook. ("The app" means any signed-in user, whatever their role.)

| Domain | Table | Access | Notes |
|--------|-------|--------|-------|
| Identity | `users` | update `full_name`, `avatar_path` only | `role` locked. Anonymised, never deleted. |
| | `businesses` | RW (own, except `verification_status`) | PK is the owner's user id. `cr_number` is 10 digits, unique, and can't change once the business is `verified` (migration 86 raises `cr_number_locked`, `42501`). A new `company_name` or `cr_number` sends a `pending` or `verified` business back to `unverified` and clears `verified_at` and `verified_by` (trigger `businesses_reset_verification`, migration 02); to be verified again it uploads new documents and calls `request_business_verification()`. `city`: where the business works, picked by the contractor on the edit profile screen (GRA-60) from the `geocode` search and saved as the Arabic city name `geocode` gives for that place, like the cities of saved addresses, so `is_in_my_city` (§7) matches them. |
| | `business_documents` | insert while unverified/rejected | Files in the private `business-documents` bucket. |
| | `user_identity` | RO (own row only) | ID/iqama (`national_id`, 10 digits starting with 1 or 2, unique) and `phone` (`+9665XXXXXXXX`). Written only by `complete_client_profile()`; read through `v_my_identity`. Admins see the ID number of someone waiting for review, as `owner_national_id` in the two admin queues, through `private.admin_national_id()` (migration 65), and, since migration 76, the ID number, phone and email of every user in `v_admin_users` (a maintainer's decision, 2026-10-22). Personal data: never log it. |
| | `user_suspensions` | RO | Written by admin RPC. |
| | `user_presence` | RO | When each user was last seen, and whether they have the app open (`online_until` in the future). Written only by `set_my_presence()`; read through `v_public_profiles` (§14). |
| | `addresses` | RW (owner only, delete allowed) | Private. A project's taker sees the site address only through the internal helper `private.project_site_address()` (private schema, not callable from the app). Both sides read it as `v_my_projects.site_address`; `v_my_projects.address_id` is returned to the owner only. |
| Projects | `projects` | insert as owner; edits limited | `taker_id` only by `accept_offer()`. `status` only by `set_project_status()` / `accept_offer()`. `deed_storage_path`: the ownership deed in the private `project-deeds` bucket; must be inside the owner's folder (`projects_deed_path_in_owner_folder`). `deed_status`: `none → under_review → verified | rejected`, decided by `admin_set_project_deed_verification()`; `deed_submitted_at` is when the deed was sent. A project whose deed is `under_review` or `rejected` can't be `open` (migration 64): it starts as a draft, and verifying the deed publishes it. |
| | `project_offers` | insert/edit while `pending` | Decided by `accept_offer()`, `reject_offer()`, `withdraw_offer()`. |
| | `project_tasks` | propose as taker | `status` only by `set_task_status()`, `submit_task_update()`, `decide_task_update()`. |
| | `project_task_updates` | RO | Sent by `submit_task_update()`; decided by `decide_task_update()`. At most one `pending` update per task. Evidence photos in the private `task-evidence` bucket. A rejected update can carry up to 3 `rejection_photo_paths` from the client, in the client's own `task-evidence` folder (migration 79; `'{}'` on every other update). Realtime enabled. |
| | `project_reports` | insert (taker, while project in progress) | "publishUpdate". |
| | `project_payments` | RO | Stages created by `add_payment_stage()`. |
| | `bank_transfers` | RO | Receipts in the private `bank-transfer-receipts` bucket. |
| | `contractor_bank_details` | RW (own row, contractor; no delete) | Where clients send bank transfers: one row per contractor (PK is the contractor's user id) with `beneficiary_name`, `bank_name` and `iban`. Only a user with a business, while their account is active (not closed or suspended), writes it. Saudi IBANs only: spaces and dashes are removed, Arabic-Indic digits become 0-9 and letters are upper-cased, then the shape (`SA` + 22 characters) and the check digits are verified. Invalid input raises `22023` (`invalid_iban`, `invalid_beneficiary_name`, `invalid_bank_name`). Read through `v_contractor_bank_details` (§7). Deleted when the account is closed (migration 78). Personal data: never log it. |
| Marketplace | `marketplace_items` | RW (seller) | Stock reduced only by `checkout()`. Delete = set `deleted_at`. `category` (`marketplace_category`, default `other`) since migration 82. |
| | `marketplace_item_photos` | RO | Up to 6 photos per item, in order (`position` 0 to 5, `storage_path` in `images`). Written only by `set_marketplace_item_photos()`; read through `photo_paths` of the item views (§7). Migration 82. |
| | `orders`, `order_items` | RO | Created by `checkout()`. Paid only by the payment webhook, or by the demo payment (§15). Price, name and `orders.delivery_address` are snapshots. |
| Social | `chats`, `chat_members` | RO | Via `start_chat()`, `add_chat_member()`, `remove_chat_member()`, `mark_chat_read()`. |
| | `messages` | insert only | Insert `{chat_id, content}`, a photo `{chat_id, attachment_path, attachment_mime}`, or both; `sender_id` comes from the session. A message has text, a photo, or both (migration 83). |
| | `project_evidence_exports` | RO | Every signed export of a project's evidence (GRA-72's PDF): project, who, when, `fingerprint`, `signature`, `key_id`. Inserted only by the `project-evidence` Edge Function; read through `v_project_evidence_exports` (§7). Migration 84. |
| | `notifications` | RO (own rows) | Written by the server only: insert a row to notify a user (§13). Read through `v_my_notifications`; `read_at` set by `mark_notifications_read()`. |
| | `notification_preferences` | RO (own rows) | Whether the user gets the push and pop-up of each `notification_group` (no row means on). Written only by `set_notification_preference()`; read through `v_my_notification_preferences` (§7, §13). Migration 87. |
| | `reviews` | insert | Only between the two parties of a completed project or delivered order. |
| Moderation | `help_reports` | insert (reporter) | Set at most one `target_*` column. Admins use `admin_assign_help_report()` / `admin_resolve_help_report()`. |
| Audit | `status_history` | RO, append-only | Written by triggers. |
| | `payment_events` | server only | One row per gateway event id. `needs_refund` / `amount_mismatch` need an admin. |

### 3a. Direct writes the app may do (exact columns)

Writes are limited twice: by RLS (which rows) and by column-level grants (which columns). Send only these columns. Anything else is rejected by the database.

| Table | INSERT columns | UPDATE columns | DELETE |
|-------|----------------|----------------|--------|
| `users` | none (trigger creates it) | `full_name`, `avatar_path` | no |
| `businesses` | `company_name`, `cr_number`, `specialized_field`, `city` | same four | no |
| `business_documents` | `document_type`, `storage_path` | none | no |
| `addresses` | `name`, `city`, `district`, `street`, `building_number`, `postal_code` | same six | yes |
| `projects` | `title`, `description`, `budget`, `city`, `district`, `address_id`, `status`, `deed_storage_path`, `photo_paths` | `title`, `description`, `budget`, `city`, `district`, `address_id`, `deed_storage_path`, `photo_paths` | yes |
| `project_offers` | `project_id`, `amount`, `message` | `amount`, `message` | no |
| `project_tasks` | `project_id`, `title`, `description`, `amount`, `start_date` | none (use `set_task_status()`) | no |
| `project_reports` | `project_id`, `title`, `content` | `title`, `content` | no |
| `contractor_bank_details` | `beneficiary_name`, `bank_name`, `iban` | same three | no |
| `marketplace_items` | `item_name`, `description`, `price`, `stock_quantity`, `is_active`, `category` | same six, plus `deleted_at` (soft delete) | no |
| `messages` | `chat_id`, `content`, `attachment_path`, `attachment_mime` | none | no |
| `reviews` | `target_user_id`, `project_id` or `order_id`, `rating`, `comment` | `rating`, `comment` | yes |
| `help_reports` | `report_type`, `description`, one `target_*` column | none | no |

Every other table is read-only from the app. `projects.status` can be set on insert only (to start as `draft` or `open`); after that it changes through `set_project_status()`.

## 4. Enums (mirror these exactly in Dart)

| Enum | Values |
|------|--------|
| `app_role` | `user`, `admin` |
| `verification_status` | `unverified`, `pending`, `verified`, `rejected`, `suspended` |
| `deed_verification_status` | `none`, `under_review`, `verified`, `rejected` |
| `project_status` | `draft`, `open`, `in_progress`, `completed`, `cancelled` |
| `offer_status` | `pending`, `accepted`, `rejected`, `withdrawn` |
| `task_status` | `proposed`, `accepted`, `done`, `approved`, `rejected` |
| `task_update_state` | `in_progress`, `done` |
| `task_update_decision` | `pending`, `accepted`, `rejected` |
| `payment_status` (project stage) | `pending`, `processing`, `paid`, `failed`, `refunded`, `cancelled` |
| `project_payment_method` | `gateway`, `wallet`, `bank_transfer` |
| `bank_transfer_status` | `pending`, `confirmed`, `rejected`, `cancelled` |
| `order_status` | `pending_payment`, `paid`, `shipped`, `delivered`, `cancelled`, `refunded` |
| `payment_method` (orders) | `mada`, `credit_card`, `apple_pay`, `stc_pay`, `bank_transfer` |
| `marketplace_category` | `building_materials` «مواد البناء», `steel_metals` «الحديد والمعادن», `wood` «الأخشاب», `tools_equipment` «الأدوات والمعدات», `electrical_lighting` «الكهرباء والإنارة», `plumbing_sanitary` «السباكة والأدوات الصحية», `paints` «الدهانات», `insulation` «العزل», `flooring_tiles` «الأرضيات والبلاط», `doors_windows` «الأبواب والنوافذ», `hvac` «التكييف والتهوية», `safety` «الأمن والسلامة», `outdoor` «الحدائق والمظلات», `other` «أخرى» |
| `notification_group` | `messages` «الرسائل», `projects` «العروض والمشاريع», `tasks` «مهام المشروع», `marketplace` «الطلبات والسوق» |
| `report_type` | `fraud`, `scam`, `harassment`, `spam`, `inappropriate_content`, `payment_issue`, `technical_issue`, `other` |
| `report_status` | `open`, `in_review`, `resolved`, `dismissed` |
| `business_document_type` | `commercial_registration`, `vat_certificate`, `national_address`, `other` |

The Dart mirrors live in `lib/core/enums/` (see `APP_ARCHITECTURE.md` §6).

## 5. How a project moves

1. The owner inserts a project (`projects`, as `draft` or `open`). A draft is published with `set_project_status()`. Open projects appear in `v_open_projects`. A project with an ownership deed always starts as a draft: an admin reviews the deed in `v_admin_deed_queue`, and `admin_set_project_deed_verification()` publishes the project when it verifies the deed. Until then nobody can publish it (`deed_not_verified`). A rejected deed keeps the project a draft; a new `deed_storage_path` sends it back to review.
2. A business sends an offer (`project_offers`) and may edit or `withdraw_offer()` while it is `pending`.
3. The owner calls `accept_offer(p_offer_id, p_expected_amount)`. The expected amount protects against the offer changing at the last second. This assigns the taker. From here the project can be synced to the blockchain.
4. The taker proposes tasks (`project_tasks`). `set_task_status()` moves them `proposed → accepted | rejected` (and supports direct status moves). On an accepted task, the taker sends updates with `submit_task_update(p_task_id, p_proposed_state, p_note, p_photo_paths)`: an `in_progress` update is recorded as `accepted` immediately; a `done` update requires at least one evidence photo in `task-evidence`, starts as `pending` (at most one pending per task), and moves the task `accepted → done`. The owner decides a pending update with `decide_task_update(p_update_id, p_decision, p_rejection_reason, p_rejection_details, p_rejection_photo_paths)`: accepting moves the task `done → approved` and creates its payment stage when priced; rejecting with a reason moves the task back `done → accepted`. A rejection may attach up to 3 photos (migration 79), uploaded first to `task-evidence` under the owner's own folder; photos with `accepted` raise `rejection_photos_only_when_rejected`, more than 3 `too_many_photos`, a path outside the owner's folder `invalid_rejection_photo_path`, and a file that isn't uploaded `rejection_photo_not_uploaded` (all `22023`). `start_date` / `finish_date` are optional Riyadh calendar days.
5. Payment stages are created by `add_payment_stage()` and paid by gateway (`attach_payment_intent()` then the webhook calls `record_payment_event()`), wallet, or bank transfer to the contractor's account in `v_contractor_bank_details` (`submit_bank_transfer()` then `confirm_bank_transfer()` / `reject_bank_transfer()`). `cancel_payment_stage()` cancels an unpaid stage.
6. While the project is in progress the taker posts `project_reports`.
7. When completed, both parties can leave a `reviews` row.

## 6. RPC catalogue

All are `SECURITY DEFINER` and check the caller inside. Call with `supabase.rpc('<name>', params: {...})`. Parameter names start with `p_`.

| Area | Functions |
|------|-----------|
| Projects and offers | `accept_offer(p_offer_id, p_expected_amount)`, `reject_offer(p_offer_id)`, `withdraw_offer(p_offer_id)`, `set_project_status(p_project_id, p_status)` |
| Tasks | `set_task_status(p_task_id, p_status)`, `submit_task_update(p_task_id, p_proposed_state, p_note, p_photo_paths)`, `decide_task_update(p_update_id, p_decision, p_rejection_reason, p_rejection_details, p_rejection_photo_paths)` |
| Project payments | `add_payment_stage(p_project_id, p_amount, p_description)`, `cancel_payment_stage(p_payment_id)`, `attach_payment_intent(p_gateway_reference, p_order_id, p_project_payment_id, p_method)`, `submit_bank_transfer(p_payment_id, p_storage_path, p_bank_reference)`, `confirm_bank_transfer(p_transfer_id)`, `reject_bank_transfer(p_transfer_id, p_reason)` |
| Webhook (server) | `record_payment_event(...)` |
| Marketplace | `checkout(p_items jsonb, p_payment_method, p_address_id)`, `cancel_order(p_order_id)`, `mark_order_shipped(p_order_id)`, `confirm_order_delivered(p_order_id)`, `expire_stale_orders(p_older_than)`, `set_marketplace_item_photos(p_item_id, p_paths)`, `simulate_order_payment(p_order_id, p_card_brand, p_card_last4, p_succeed)` (demo only, §15) |
| Chat | `start_chat(p_other_user_id, p_project_id)`, `add_chat_member(p_chat_id, p_user_id)`, `remove_chat_member(p_chat_id, p_user_id)`, `mark_chat_read(p_chat_id)` |
| Business | `request_business_verification()` |
| Account | `complete_client_profile(p_full_name, p_national_id, p_phone)`, `delete_my_account()` |
| Notifications | `mark_notifications_read(p_ids)` (all of the caller's when `p_ids` is null; returns how many changed), `set_notification_preference(p_group, p_enabled)` (mutes or unmutes one group, §13) |
| Presence | `set_my_presence(p_online)`: `true` every minute while the app is open, `false` when it goes to the background (§14) |
| Admin | `admin_set_user_role`, `admin_set_user_suspension`, `admin_set_business_verification`, `admin_set_project_deed_verification`, `admin_assign_help_report`, `admin_resolve_help_report`, `admin_remove_listing`, `admin_blockchain_resync(p_project_id)` |
| Blockchain sync (server only) | `blockchain_sync_claim`, `blockchain_sync_snapshot`, `blockchain_sync_complete`. They need the shared secret. **The app never calls these.** |
| Project evidence (server only) | `project_evidence_collect`, `project_evidence_record`, for the `project-evidence` Edge Function (migration 84). They need the shared secret `project_evidence_secret` and are granted to `service_role` only. `project_evidence_config`, `project_evidence_store_signing_key` (migration 90): the function's keys in the Vault, `service_role` only. **The app never calls these.** |
| Push (server only) | `push_claim`, `push_complete`, for the `send-push` Edge Function (§13). They need the shared secret. **The app never calls these.** |

### Edge Functions the app calls

Call with `supabase.functions.invoke('<name>', body: {...})` from a `datasource/`, signed in: the user's session is sent with it.

| Function | Body | Returns |
|----------|------|---------|
| `geocode` | `lat`, `lng` (numbers), optional `language` (`ar` default, or `en`) | The address of that point, from Google: `city`, `district`, `street`, `building_number`, `postal_code` (the `addresses` columns of §3a), plus `additional_number` and `short_address` (the Saudi national address, e.g. `RAYB6780`) and `formatted_address`. A field Google doesn't know is `null`; the user types it. Errors: `400` `invalid_body` / `invalid_coordinates`, `401` `unauthorized` (signed-in users only), `502` `geocoder_unavailable`. |
| `geocode` (search) | `query` (2 to 100 characters: a city, district or street), optional `language`, optional `lat`, `lng` (preferred nearby, within 50 km) | `suggestions`: places in Saudi Arabia matching it, from Google Places Autocomplete, each `place_id`, `title` (e.g. «العزيزية») and `subtitle` (where it is, or `null`). Errors: `400` `invalid_query`, then as above. |
| `geocode` (place) | `place_id` (from a suggestion) | Where it is: `lat`, `lng`, and `viewport` (`south`, `west`, `north`, `east`: wide for a city, narrow for a street) or `null`. Errors: `400` `invalid_place`, then as above. |
| `blockchain-health` | none (`{}`) | Admins only, read only: the Fabric REST API's `GET /health`, in the same shape as `blockchain-sync` with `{"check": true}`: `check` (`ok` when the API answered 200, else `failed`), `blockchainHttpStatus` (the API's status; absent when it didn't answer), `blockchain` (the API's JSON answer: `status` (`healthy`, …), `timestamp`, `nodes` (`{ "<node>": { "status" } }`), `channel` (`inSync`, `peers: { "<peer>": { "height" } }`)) and `error` (a sentence, when it failed). `200` when the API answered 200; `502` with the same body when it answered another status or couldn't be reached. The network is healthy only when `check` is `ok` and `blockchain.status` is `healthy`. Errors: `401` (no or invalid session), `403` (not an active admin), `502` `{ error }` without `check` (the session or role couldn't be checked), `500` (secrets missing). |
| `project-evidence` | `project_id` | A project's signed evidence, for its PDF (GRA-72): `export_id`, `exported_at`, `evidence` (the project, client, contractor, agreed price, tasks with their last update, payments with their method and bank transfer, the sync state, the record the sync sends, the chain's copy and the `comparison`), `comparison` (`matches`, then each field, milestone and payment with `database`, `chain` and `matches`), `fingerprint` (SHA-256 of the evidence's canonical JSON, hex), `signature` (Ed25519 of the same JSON, base64), `key_id` and `public_key` (base64url). Only the project's owner, its taker or an admin. Errors: `400` `invalid_body`, `401` `unauthorized`, `403` `not_allowed`, `404` `project_not_found`, `409` `not_on_chain` (no accepted offer) / `not_on_chain_yet` (the sync hasn't copied it), `502` `ledger_unavailable`, `504` `timeout`, `500` `not_configured`. It never answers without the chain's copy. |

`geocode` holds the Google key as the server secret `GOOGLE_MAPS_SERVER_KEY`; the app never sees it. The search and the place need the **Places API (New)** enabled for that key, besides the Geocoding API. It is deployed with `verify_jwt` off and checks the caller's session itself. Its source is in `supabase/functions/geocode/`.

`blockchain-health` reads the blockchain secrets `BLOCKCHAIN_API_URL` and `BLOCKCHAIN_API_KEY`, shared with `blockchain-sync` (§9); the app never sees them. It is deployed with `verify_jwt` on (the caller sends their session JWT as `Authorization: Bearer …` and the publishable key as `apikey`), then checks the session and that `users.role` is `admin` and not deleted itself, with the service role. Its source is in `supabase/functions/blockchain-health/`.

`project-evidence` (migration 84) reads the database through `project_evidence_collect()` with the service role and the shared secret `PROJECT_EVIDENCE_SECRET` (the Vault secret `project_evidence_secret`), reads the chain like `blockchain-sync` (`BLOCKCHAIN_API_URL`, `BLOCKCHAIN_API_KEY`, `X-Org: platform`), compares the two with `blockchain-sync`'s own rules (`supabase/functions/_shared/reconcile.ts`), and signs with the Ed25519 key `EVIDENCE_SIGNING_KEY` (PKCS#8 DER, base64) under the name `EVIDENCE_SIGNING_KEY_ID`. Since migration 90 these three secrets are optional: what isn't set on the function comes from the Vault through `project_evidence_config()` (`project_evidence_secret`, `evidence_signing_key`, `evidence_signing_key_id`), and when there is no key at all the first export makes an Ed25519 key on the server and stores it with `project_evidence_store_signing_key()`, which keeps only the first key, so earlier PDFs can always be checked. To check a PDF: take its `evidence`, write it as canonical JSON (every object's keys sorted, no spaces), compare its SHA-256 with `fingerprint` and with the export's row in `v_project_evidence_exports`, and verify `signature` over the same text with the public key. Deployed with `verify_jwt` off; it checks the caller's session itself. Its source is in `supabase/functions/project-evidence/`.

`send-push` and `blockchain-sync` are not among them: the database calls them (§13, §9).

`complete_client_profile()` finishes client sign-up. Call it once, after email OTP verification (before that there is no session). `p_phone` is the 9 digits starting with 5, without `+966`. It sets `users.full_name`, saves the `user_identity` row and returns `'created'`, or `'already_registered'` (and changes nothing) when the account already finished sign-up. Use that result, not `v_my_profile`, to tell a new account from an existing one: the sign-up trigger always creates the `users` row. Errors: `22023` for invalid input (`ValidationFailure`), `23505` when the ID/iqama number belongs to another account (`ConflictFailure`).

## 7. Views (what the app reads)

| Domain | Views |
|--------|-------|
| Profile | `v_my_profile`, `v_public_profiles`, `v_my_addresses`, `v_my_identity` |
| Business | `v_business_documents`, `v_admin_verification_queue`, `v_contractors` |
| Projects | `v_open_projects`, `v_my_projects`, `v_project_offers`, `v_project_tasks`, `v_project_task_updates`, `v_project_reports`, `v_project_payments`, `v_bank_transfers`, `v_contractor_bank_details`, `v_admin_deed_queue` |
| Marketplace | `v_marketplace_items`, `v_my_orders`, `v_order_items`, `v_order_status_history` |
| Chat | `v_my_chats`, `v_chat_messages` |
| Reviews and reports | `v_reviews`, `v_my_help_reports`, `v_admin_help_reports` |
| Notifications | `v_my_notifications`, `v_my_notification_preferences` |
| Blockchain | `v_admin_blockchain_sync`, `v_admin_blockchain_summary`, `v_admin_blockchain_uptime`, `v_project_evidence_exports` |
| Admin | `v_admin_dashboard`, `v_admin_users`, `v_admin_marketplace_items` |

Rule: add a new screen's read by adding or reusing a `v_*` view (proposed in a PR), not by reading a base table with joins in Dart.

`v_contractors` is the client's directory of verified contractors (migration 61): city, rating, `completed_project_count`, and `is_in_my_city` (the contractor's city is the city of the caller's latest saved address). Order by `is_in_my_city` first to show the client's city first.

`v_my_profile` has `city` since migration 86: the city of the signed-in user's business (null for a client, and until the contractor sets it).

`v_public_profiles` also has `last_seen_at` and `is_online` (migration 66, §14).

`v_my_projects` returns the projects of both sides. Filter with `my_role`: `owner` rows belong to the client screens, `taker` rows to the contractor screens. The owner also gets `deed_status` and `deed_rejection_reason` (null for the taker). Both sides get `photo_paths` (migration 71): the project's photos as paths in the public `images` bucket, an empty array when there are none; show one with the bucket's public URL. `v_open_projects` has the same `photo_paths` since migration 80 (never the deed).

`v_project_task_updates` has `rejection_photo_paths` since migration 79: the photos the client attached to a rejected update, paths in the private `task-evidence` bucket (signed URLs), an empty array otherwise. The project's owner and taker can read them.

`v_contractor_bank_details` (migration 78) is the bank account a contractor is paid on by bank transfer: `contractor_id`, `beneficiary_name`, `bank_name`, `iban` (clean: `SA` and 22 characters, no spaces), `created_at`, `updated_at` and `is_mine`. The contractor sees their own row (`is_mine`), the owner of a project sees its taker's row while the project is `in_progress` or `completed` (filter by `contractor_id` = `v_my_projects.taker_id`), and admins see every row. No row means the contractor hasn't added their details yet. The contractor saves them by inserting the three columns of §3a the first time and updating them afterwards; the row can't be deleted. While a verified contractor has no row, the server reminds them with a `bank_details_missing` notification (migration 85, §13), which opens the bank details screen.

`v_admin_verification_queue` (pending licenses) and `v_admin_deed_queue` (deeds `under_review`, with the project and its owner) return rows to admins only. Order both by `requested_at`, oldest first. They show the requester's name, photo, `member_since` and `owner_national_id` (their ID/iqama number, null when they never gave one), never their phone.

`v_admin_dashboard` (migration 73) is one row of the platform's counts for the admin dashboard, returned to admins only (no row for anyone else): active users (not deleted, not suspended, without admins), clients (users with no business who aren't admins), businesses and verified businesses, projects in total and per status, marketplace items listed and on the market now, pending licenses and deeds (the same rules as the two queues above, so the numbers always match the review tab), open support tickets (`help_reports` still `open`) and, since migration 74, `online_users`: users with the app open now by the rule of `is_online` (§14), admins left out.

`v_admin_users` (migration 75) is every user as an admin sees them, closed accounts included, returned to admins only: name, photo, `role`, `member_since`, last seen and online, `is_deleted`, `is_me` (the admin reading it), the business (company, specialty, city and `verification_status`, any status), the open suspension (`is_suspended`, reason, `suspended_at`, `suspended_by_name`) and activity counts (projects as a client and as a contractor, listings not deleted, reports about them still open or in review). Since migration 76 it also has `email` (from Supabase Auth), `phone` and `national_id` (from `user_identity`; null for someone who never finished sign-up or whose account is closed), through the admin-only lookups `private.admin_user_email()`, `private.admin_user_phone()` and `private.admin_national_id()`. The actions are `admin_set_user_suspension()` and `admin_set_user_role()`.

`v_admin_marketplace_items` (migration 77) is every listing not deleted by its seller, hidden and removed ones included, returned to admins only: the item, its seller (name, photo, verified business, rating, from `v_public_profiles`), one `status` (`removed` by an admin, `hidden` by the seller, `out_of_stock` or `live`, in that order), the removal (`removed_at`, `removal_reason`, `removed_by_name`) and counts (`order_count`, `open_report_count` still open or in review). Removing a listing is `admin_remove_listing()`.

`v_admin_blockchain_sync` and `v_admin_blockchain_summary` (migration 81) are the blockchain sync of §9, returned to admins only (no row for anyone else); the `blockchain_sync` schema itself stays closed. `v_admin_blockchain_sync` has one row per contracted project: the project (`project_id`, `project_title`, `project_status`), the client (`owner_id`, `owner_name`, null when they have no name) and the contractor (`contractor_id`, `contractor_name`: the company), one `sync_status` (`failed`, `retrying`, `waiting` or `synced`, §9), and the sync's `version`, `attempts`, `last_attempt_at`, `next_attempt_at` (only while it waits), `synced_at` (the last successful sync), `last_outcome` (`ok`, `retry` or `failed`) and `last_message`. `v_admin_blockchain_summary` is one row: `projects` and the count of each `sync_status` (`synced`, `waiting`, `retrying`, `failed`), `last_synced_at`, and the cron job `blockchain-sync-retry`: `retry_job_active`, `retry_job_schedule`, `retry_job_last_run_at` and `retry_job_last_status` (pg_cron's: `succeeded`, `failed`, `running`, …). `admin_blockchain_resync(p_project_id)` marks one contracted project to sync again; the project shows `waiting` until the sync runs. Errors: `42501` (not an admin), `22023` (`project_required`), `P0002` (`sync_project_not_found`: not a contracted project).

`v_admin_blockchain_uptime` (migration 89) is one row, returned to admins only (no row for anyone else): the blockchain network's uptime from the uptime monitor, which checks the network every 2 minutes through `blockchain-sync`'s read-only check mode and keeps each check in the closed `uptime_test` schema. `checks_24h` and `healthy_24h` are the answered checks of the last 24 hours and how many found the network healthy; `uptime_pct_24h` is their share in percent (2 decimals, `null` with no check). `last_check_at` and `last_check_ok` are the last answered check; `monitor_running` is whether the monitor's job `watad-uptime-test-24h` is active and has no end time behind it. A check that failed at Supabase's Edge Function gateway (HTTP 503) never reached the blockchain and isn't counted.

`v_marketplace_items` and `v_admin_marketplace_items` have `category` and `photo_paths` since migration 82: the item's photos in order, paths in the public `images` bucket (an empty array when there are none; show one with the bucket's public URL). `v_my_orders` has `delivery_address` since migration 82: the buyer's address as it was at checkout (`name`, `city`, `district`, `street`, `building_number`, `postal_code`, `formatted_address`; null on older orders). The seller sees only this copy, never the buyer's saved addresses.

`v_order_items` has `photo_path` since migration 91: the first photo (position 0) of the listing each line came from, a path in the public `images` bucket, or null when the listing has no photo or the caller can no longer see it (show it with the bucket's public URL, the placeholder otherwise). The line's name and price stay the copies taken at checkout.

`v_order_status_history` (migration 88) is the timeline of an order: one row per status change, `order_id`, `old_status` (null for the first row, when the order was created), `new_status` and `changed_at`, for the order's buyer, its seller and admins (the RLS of `status_history`). Filter by `order_id` and order by `changed_at`. It never shows the change's note or who made it.

**Marketplace writes (migration 82).** `checkout(p_items, p_payment_method, p_address_id)` needs one of the buyer's own addresses (`v_my_addresses`) and copies it into the order: errors `22023` `address_required`, `P0002` `address_not_found` (not the buyer's). `set_marketplace_item_photos(p_item_id, p_paths)` makes the item's photos exactly `p_paths`, in that order (an empty array removes them). Upload the files first, to `images` at `<seller id>/marketplace/<item id>/<file>`. Only the seller, while the item isn't deleted or removed by an admin. Errors: `P0002` `item_not_found`, `42501` `item_not_editable`, `22023` `too_many_photos` (more than 6), `duplicate_photo`, `invalid_photo_path`, `photo_not_uploaded`.

`v_chat_messages` has `attachment_path` and `attachment_mime` since migration 83 (null for a message without a photo), and `content` is null for a photo without text. Show the photo through a short-lived signed URL of `chat-attachments` (§8), never a public link. `v_my_chats.last_message` reads «📷 صورة» for a photo without text, and so does the body of its `message` notification (§13).

**Sending a photo (migration 83).** Upload it to `chat-attachments` at `<chat id>/<file id>.<ext>` (`jpg`, `jpeg`, `png` or `webp`), then insert the message with `attachment_path` set to that path and `attachment_mime` to `image/jpeg`, `image/png` or `image/webp`, with or without `content`. A path outside that chat's own folder, a path without its type, or a message with neither text nor a photo is refused (`23514`).

`v_project_evidence_exports` (migration 84) is every signed evidence export of a project, for its owner, its taker and admins: `id` (the PDF's export id), `project_id`, `exported_by`, `exported_by_name`, `exported_at`, `fingerprint`, `signature` and `key_id`. A PDF matches its export when its fingerprint is the row's.

`v_my_notification_preferences` (migration 87) is every `notification_group` with `push_enabled`: whether the signed-in user gets its push and pop-up, `true` for a group they never set. Save a switch with `set_notification_preference(p_group, p_enabled)` (`22023` when either is null).

This file does not list view columns. Never guess a column name: read it from the SQL in `supabase/migrations/`, or query `information_schema.columns` (read-only) through the Supabase MCP or CLI, or ask a maintainer.

## 8. Storage buckets

| Bucket | Public | Contents | Path rule |
|--------|--------|----------|-----------|
| `avatars` | yes | profile pictures | `<user id>/<file name>`, saved in `users.avatar_path` (never an external URL) |
| `images` | yes | general images (e.g. listings, project photos) | `<user id>/projects/<file name>` for project photos; `<seller id>/marketplace/<item id>/<file name>` for item photos, saved with `set_marketplace_item_photos()` |
| `business-documents` | **no** | verification documents | path saved in `business_documents.storage_path` |
| `bank-transfer-receipts` | **no** | transfer receipts | path saved in `bank_transfers.storage_path` |
| `project-deeds` | **no** | ownership deeds of projects (legal documents) | `<owner id>/<file name>`, saved in `projects.deed_storage_path` |
| `chat-attachments` | **no** | chat photos (JPEG, PNG, WebP up to 10 MB) | `<chat id>/<file id>.<ext>`, saved in `messages.attachment_path`. Only the chat's members upload to or read its folder (`private.my_chat_ids()`, as for `messages`); nobody updates or deletes, as messages are insert-only (migration 83) |
| `task-evidence` | **no** | task update evidence photos (JPEG, PNG, WebP up to 10 MB) | `<taker id>/<file name>`, saved in `project_task_updates.photo_paths`; the owner's rejection photos in `<owner id>/<file name>`, saved in `project_task_updates.rejection_photo_paths` (migration 79). Uploads only while the project is `in_progress`. |

Use signed URLs for the private buckets. Never make them public.

Every upload goes through `AppStorageUpload.upload()` (`lib/core/supabase/app_storage_upload.dart`), which names the object `<folder>/<milliseconds>_<16 random hex digits>.<ext>`: the `<file name>` above is always this generated, ASCII-only name, never the name of the picked file. Storage refuses keys with non-ASCII or invisible characters (`400` "Invalid key"), and picked names are often Arabic, hold spaces or emoji, and on iOS come wrapped in direction marks (U+200E, U+2068, U+2069). `<ext>` is `pdf`, `jpg`, `png` or `webp`, from the file's first bytes or its extension. Keep the picked name for display only.

**`project-deeds`** (migration 60). Deeds prove who owns a property, so they're locked down:

| Who | Upload | Read | Replace or delete |
|-----|--------|------|-------------------|
| The project's owner | yes, into `<their user id>/` only, while not suspended | their own files | no: a new deed is a new file, then a new `deed_storage_path` |
| Admins | no | every deed, to review it | no |
| Contractors, other clients, signed-out users | no | no | no |

- Files are PDF, JPEG or PNG, at most 10 MB. The bucket refuses anything else.
- `projects.deed_storage_path` must start with the project owner's id (a check constraint), so a client can't point their project at someone else's deed.
- The path itself is a column of `projects`, so whoever can see the project row can read the path text. The file stays protected: only the owner and admins can download it, through a signed URL.

## 9. Blockchain

**Who writes:** only the `blockchain-sync` Edge Function. The app does not.

**When:** the database calls the function (`pg_net`) right after a relevant row changes, and `pg_cron` job `blockchain-sync-retry` calls it every 2 minutes as a retry safety net.

**Security:** the function is deployed with `verify_jwt = false` because it checks its own shared secret: the header `x-sync-secret` must match the secret in Vault (`blockchain_sync_secret`), and each database call re-checks it. Without it the answer is 403. Function secrets: `BLOCKCHAIN_API_URL`, `BLOCKCHAIN_API_KEY`.

**What is synced:** only projects that have an accepted offer. Marketplace data is never synced.

**How:** it compares the database snapshot (`blockchain_sync_snapshot`) with the chain (`GET /projects/{id}`) and writes only the difference, so retries are safe and never create duplicates:

| Situation | Call |
|-----------|------|
| Not on chain | `POST /projects` |
| Data differs | `PUT /projects/{id}` |
| New paid payment | `POST /projects/{id}/payments` |

Payments are **append-only on the chain**. If a payment differs or disappears in the database, the sync reports `NEEDS ATTENTION` and a person must look at it.

**The state of each project** is a row of `blockchain_sync.state` (migration 49). Admins read it through `v_admin_blockchain_sync` and `v_admin_blockchain_summary` (§7, migration 81), as one `sync_status`:

| `sync_status` | `blockchain_sync.state` | Meaning |
|---|---|---|
| `synced` | not `dirty`, `last_outcome = 'ok'` | The chain matches the database (also a project that has no accepted offer, so nothing to copy) |
| `waiting` | `dirty`, not after a retry | A change waits to be copied: the function runs right away, or within 2 minutes |
| `retrying` | `dirty`, `last_outcome = 'retry'` | An attempt failed for a reason that may pass (the API didn't answer, rejected the key, `404`, `409`, `429`, `5xx`); it is tried again after 15 s, doubling up to an hour |
| `failed` | not `dirty`, `last_outcome = 'failed'` | The API refused the record (another `4xx`), or the run reported `NEEDS ATTENTION`. It is not retried: a person fixes the data, then resyncs |

An admin resyncs one project with `admin_blockchain_resync(p_project_id)` (§6); it calls `blockchain_sync.resync()` for that project only. `blockchain_sync.resync()` without a project marks every contracted project; the app doesn't offer that. The admin checks whether the API answers with the `blockchain-health` Edge Function (§6).

**Source:** `supabase/functions/blockchain-sync/` (`index.ts`, `handler.ts`) and `supabase/functions/_shared/reconcile.ts`, which decides what to write and what needs attention, shared with `project-evidence` (§6) so both use the same comparison rules. Deploy it with `supabase functions deploy blockchain-sync --no-verify-jwt`. Its body `{"check": true}` tests the secret and calls the API's `GET /health` without writing anything.

**Evidence:** the `project-evidence` Edge Function (§6, migration 84) reads a project's chain record (`GET /projects/{id}`) next to what the sync sends, marks each field, milestone and payment as matching or not, and signs the result for the project's PDF. The database still stores no blockchain transaction id.

**On-chain project record:** `id`, `owner`, `ownerId`, `ownerEmail`, `contractor`, `contractorId`, `contractorEmail`, `agreedPrice`, `currency` (SAR), `milestone[]` (`description`, `startDate`, `finishDate`, `status`), `payments[]` (`id`, `amount`, `date`, `note`). Task `start_date` and `finish_date` map to `startDate` and `finishDate`. Changing this shape needs a maintainer's approval, the Fabric chaincode and REST API change together with the Edge Function.

## 10. Security checklist for every change

- Every table has RLS enabled. A new table without RLS policies is a bug.
- The app uses only the anon key. A key that can bypass RLS never leaves the server.
- A new state change is a new RPC with its own checks, not a looser policy.
- A new view or table starts with Supabase's default privileges: everything, for `anon` and `authenticated`. Revoke them from `public`, `anon` and `authenticated`, then grant back only what the app needs (`select` to `authenticated` for a view).
- The app gets INSERT/UPDATE only on the columns in section 3a. A new writable column needs an explicit grant in a migration, and section 3a must be updated.
- Sensitive files stay in private buckets. A private bucket's policies say exactly who uploads (usually `<user id>/` only) and who reads (the owner, plus admins when they review). Leave out UPDATE and DELETE policies unless a screen needs them.
- A column that stores a path into a private bucket gets a check that the path is inside the row owner's folder (e.g. `projects_deed_path_in_owner_folder`), so nobody can attach someone else's file.
- Run the Supabase security advisor after any schema change and fix what it reports.

## 11. Migrations

- Every applied migration is in `supabase/migrations/`, numbered in order (`00_setup` … `88_v_order_status_history` are applied, then the four unnumbered `uptime_test_*` migrations of 2026-11-16 to 2026-11-18 (the blockchain uptime monitor), then `89_admin_blockchain_uptime`, `90_project_evidence_signing_key` and `91_v_order_items_photo`; the next is `92_...`), so `supabase migration list` shows the same versions in the repo and on the live project. Files 00 to 55 were fetched from the live history (`supabase migration fetch`), exactly as they were applied. One version per migration: check `supabase_migrations.schema_migrations` before picking a timestamp, as two files with the same version break the history.
- One topic per migration. Never edit an applied migration; add a new one.
- A maintainer applies new migrations with `supabase db push`. If the CLI says the history doesn't match, a file is missing or misnamed: fix the file. Never run `supabase migration repair --status reverted` (it erases applied history), and run `--status applied` only for SQL that has really run.
- A PR that changes the schema also updates sections 3 to 8 of this file.

## 12. Adding a feature (checklist)

1. Does the data exist in a `v_*` view and an RPC? If not, write the SQL proposal in the PR and wait for approval.
2. Build the Flutter side exactly as `APP_ARCHITECTURE.md` describes: `lib/features/<feature>/<role>/{datasource,domain,presentation}`. Only `datasource/` talks to Supabase.
3. Read through the view's real columns (section 7) into a model in `datasource/models/`. Write only the columns in section 3a, or call the RPC from section 6.
4. Use the Dart enum mirrors in `lib/core/enums/`. Never compare raw enum strings in features.
5. Add tests for the model mapping and any non-trivial bloc.
6. Run the checks from `AGENTS.md`.

## 13. Notifications

A notification is a row of `notifications` (migration 67). The server writes it; the app lists it, live; when the user doesn't have the app open, OneSignal also delivers it as a push to their phones and browsers.

**To notify a user, insert a row**, from a `SECURITY DEFINER` function or trigger, in the migration that adds the event:

```sql
insert into public.notifications (user_id, title, body, data)
values (v_user_id, '<title>', '<body>',
        jsonb_build_object('type', '<event>', '<thing>_id', v_thing_id));
```

- `title` (1 to 200 characters) and `body` (1 to 1000) are shown as they are, in one language.
- `data` says **what happened**, never where to go in the app: `type` names the event (`task_added`), and the ids of what changed come with it (`project_id`, `task_id`). Use the helper `private.notify(user_id, title, body, data)`, which skips closed accounts.
- **Where a tap goes is the app's choice:** the feature that has the screen for that event links its `type` to a route with `AppNotificationLinks` (`docs/APP_ARCHITECTURE.md` §11). A tap on the toast, the push or the row in the list opens that screen and marks the notification read; a type nothing links yet opens the notifications list.
- The app never inserts a notification, and never calls OneSignal's REST API or `send-push`.

**What notifies people already** (migrations 68, 70, 82 and 85, triggers that call `private.notify()`). Nobody is told about what they did themselves, and a notification that can't be written never stops the event:

| Event | Who is told | `data.type` (+ ids) | Pops up |
|---|---|---|---|
| A deed is verified / rejected | the project's owner | `deed_verified` / `deed_rejected` (`project_id`) | yes |
| A task is added to a project | the other side of the project | `task_added` (`project_id`, `task_id`) | yes |
| A task is accepted | the other side (the contractor, when the client accepts) | `task_accepted` (`project_id`, `task_id`) | yes |
| A task update is sent | the project's owner | `task_update_sent` (`project_id`, `task_id`, `update_id`) | yes |
| A task update is decided | the contractor (`author_id`) | `task_update_accepted` / `task_update_rejected` (`project_id`, `task_id`, `update_id`) | yes |
| A message is sent | everyone else in the chat | `message` (`chat_id`, `message_id`) | yes |
| A contractor sends an offer | the project's owner | `offer_received` (`project_id`, `offer_id`) | yes |
| An offer is accepted | the contractor who sent it | `offer_accepted` (`project_id`, `offer_id`) | yes |
| An offer is rejected (by the owner, or because `accept_offer()` took another) | the contractor who sent it | `offer_rejected` (`project_id`, `offer_id`) | no |
| A business becomes verified, or one of its offers is accepted, while it has no bank details (and once, when migration 85 is applied) | the business, if it's verified and not suspended | `bank_details_missing` (no ids) | yes |
| A marketplace order is paid (by the gateway, or the demo payment) | the seller | `order_paid` (`order_id`) | yes |
| An order is shipped (`mark_order_shipped()`) | the buyer | `order_shipped` (`order_id`) | yes |
| An order is delivered (`confirm_order_delivered()`) | the other party (the seller) | `order_delivered` (`order_id`) | yes |
| An order is cancelled (`cancel_order()`, or it expired unpaid) | the other party; both when the server cancels it | `order_cancelled` (`order_id`) | no |

A new event is one more trigger that calls `private.notify(user_id, title, body, data, pop_up)`, in its own migration. The four order events (migration 82, trigger `notifications_order_status`) belong to the `marketplace` group of the notification settings (GRA-62); add them there when that mapping lands. Their body is the order's first item name, «… وغيرها» when it has more lines.

**Then:** the new row reaches the open app through Realtime (`notifications` is in the `supabase_realtime` publication), and the trigger `notifications_push` posts its id to the `send-push` Edge Function with the Vault secret `push_secret`. The function takes the row once (`push_claim`):

| The user… | `push_status` | What they get |
|---|---|---|
| has the app open (`private.is_online()`, §14) | `in_app` | The app shows it, no push |
| doesn't | `sent` | A push through OneSignal to their devices (`external_id` = the user id, set by the app's `OneSignal.login()` after sign-in) |
| doesn't, and OneSignal refused it | `failed` | Nothing; the reason is in `push_error` |

A failed push isn't retried; the notification is still in the app's list.

**Muting a group (migration 87).** Each user can turn off the push and pop-up of a `notification_group` in settings (`set_notification_preference()`, `v_my_notification_preferences`). `private.notification_group_of(type)` is the one mapping from `data.type` to a group; a new type needs one line there:

| Group | Types |
|---|---|
| `messages` | `message` |
| `projects` | `offer_received`, `offer_accepted`, `offer_rejected` (and the project payment types, when they exist) |
| `tasks` | `task_added`, `task_accepted`, `task_update_sent`, `task_update_accepted`, `task_update_rejected` |
| `marketplace` | `order_paid`, `order_shipped`, `order_delivered`, `order_cancelled` |
| none: always sent | `deed_verified`, `deed_rejected`, `bank_details_missing`, verification and suspension |

`private.notify()` still saves every notification, so it's always in the app's list. When its group is muted, the row is saved with `pop_up = false` and `push_status = 'muted'`: the push trigger doesn't call `send-push` for it, and `push_claim()` only takes `pending` rows.

**The app** starts OneSignal at launch (`startAppServices()`), signs the device in as the Supabase user with `OneSignal.login()` and out on sign-out, and asks permission when the bell first shows on a home. It reads `v_my_notifications` (newest first: order by `created_at` desc) and marks rows read with `mark_notifications_read(p_ids)`.

**Secrets:** `ONESIGNAL_APP_ID` and `ONESIGNAL_REST_API_KEY` are secrets of `send-push` (`supabase secrets set`); the REST API key never leaves the server. The Android channels, made in OneSignal (Settings → Push & In-App → Android Notification Channels), are two more secrets: `ONESIGNAL_ANDROID_CHANNEL_POPUP` (importance **Urgent**: the push pops up over the screen, at high priority) for a notification whose `pop_up` is true, and `ONESIGNAL_ANDROID_CHANNEL_NORMAL` (sound and the drawer) for the rest. Both are Android-only. A pop-up is sent at priority 10; a normal one keeps OneSignal's default priority, so iOS, whose default is already high, delivers both at once as before. `private.notify(…, p_pop_up => true)` marks an event that should pop up (migration 69); every event of migration 68 does. The app knows only the App ID, which is public (`ONESIGNAL_APP_ID` in `.env`). Deploy the function with `supabase functions deploy send-push --no-verify-jwt`: it checks the secret itself. Its source is in `supabase/functions/send-push/`.

## 14. Presence (online now, last seen)

Migration 66. Two halves, kept up by the app on its own (`lib/core/`): screens only read them.

- **Live:** Supabase Realtime Presence on the private channel `online`. Every signed-in user joins it and tracks `{ "user_id": <id> }`, so a screen can show "online now" as it changes. Only signed-in users may join (policies on `realtime.messages`), not anyone holding the public anon key.
- **Saved:** `user_presence`. The app calls `set_my_presence(true)` every minute while it's open and `set_my_presence(false)` when it goes to the background. `last_seen_at` is the last call, and a user is online while `online_until` is in the future, so a phone that dies without saying so is offline within two minutes.

Read them from `v_public_profiles.last_seen_at` and `.is_online`; every signed-in user may see them. The server uses `private.is_online()` to send an in-app notification instead of a push (§13).

## 15. Demo payment (marketplace orders)

**Demo only, no real money.** Watad has no payment gateway yet, so a marketplace order is paid with `simulate_order_payment(p_order_id, p_card_brand, p_card_last4, p_succeed)` (migration 82). This section is the one place that describes it; replace the function when a real gateway arrives.

- Only the order's buyer, and only while it is `pending_payment`. Not for `bank_transfer` orders.
- The app sends only the card's brand (e.g. `Visa`, up to 30 characters) and its last 4 digits. **Never send, store or log a full card number or the CVV**: the function has no parameter for them.
- `p_succeed = true`: the order is paid through `record_payment_event()`, exactly as the gateway webhook would pay it. That sets `status = 'paid'`, `paid_at`, a `DEMO-…` `gateway_reference` and the card, writes a `payment_events` row (`gateway_event_id` `demo-…`) and the status history, and sends `order_paid` to the seller (§13).
- `p_succeed = false` raises `payment_declined` (`P0001`) and the order stays unpaid, so the buyer can try again until it expires.
- Errors: `P0002` `order_not_found` (not the buyer's), `40001` `order_not_awaiting_payment`, `22023` `not_a_card_payment`, `invalid_card_brand`, `invalid_card_last4`.

**Replacing it with a real gateway:** drop `simulate_order_payment()`; the app starts the payment with the gateway; the gateway's webhook calls `record_payment_event()` (§6, server only), which already pays the order the same way.
