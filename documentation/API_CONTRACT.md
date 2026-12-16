# API contract

_Generated from the database. Every call is a Postgres function invoked with the user's JWT (`supabase.rpc(name, params)`)._

Errors: a failed rule raises SQLSTATE `P0001` with a stable code in the message (mapped to friendly text in `app_exception.dart`).

Error codes: `alias_pool_exhausted`, `already_decided`, `already_revealed`, `cancel_after_acceptance`, `cannot_remove_organizer`, `chat_closed`, `empty_message`, `evidence_required`, `evidence_too_large`, `game_finished`, `game_not_active`, `game_paused`, `game_started`, `group_full`, `guessing_disabled`, `invalid_action`, `invalid_category`, `invalid_code`, `invalid_evidence`, `invalid_evidence_path`, `invalid_guess`, `invalid_report`, `invalid_settings`, `invalid_state`, `invalid_target`, `invite_code_exhausted`, `leaderboard_hidden`, `message_too_long`, `no_child_this_round`, `no_chris_this_round`, `no_guesses_left`, `not_authenticated`, `not_enough_players`, `not_found`, `not_member`, `not_organizer`, `not_revealed`, `organizer_cannot_leave`, `organizer_of_open_group`, `profile_missing`, `rate_limited`, `removed_from_group`, `reveal_before_end`, `reveal_not_allowed`, `reveal_task_exists`, `round_not_active`, `settings_locked`, `start_in_past`, `task_limit_reached`, `too_many_attempts`, `too_many_open_groups`, `too_many_rounds`

## Client RPCs (role `authenticated`)

| function | arguments | returns |
|---|---|---|
| `admin_overview` | p_group uuid | jsonb |
| `anonymise_my_account` | – | void |
| `cancel_task` | p_task uuid | void |
| `create_group` | p_name text, p_description text, p_timezone text, p_starts_at timestamp with time zone, p_reveal_at timestamp with time zone, p_settings jsonb, p_publish boolean | jsonb |
| `create_invitation` | p_group uuid, p_expires_at timestamp with time zone, p_max_uses integer | text |
| `create_task` | p_group uuid, p_title text, p_instructions text, p_category text, p_evidence_type text, p_recommendation_id text, p_reveals_identity boolean | uuid |
| `decide_join_request` | p_request uuid, p_approve boolean | void |
| `end_game_early` | p_group uuid | void |
| `get_conversations` | p_group uuid | jsonb |
| `get_leaderboard` | p_group uuid | jsonb |
| `get_reveal` | p_group uuid | jsonb |
| `get_round_view` | p_group uuid, p_round uuid | jsonb |
| `join_group` | p_code text | jsonb |
| `leave_group` | p_group uuid | void |
| `list_reports` | p_group uuid | jsonb |
| `mark_conversation_read` | p_conversation uuid | void |
| `mark_notifications_read` | p_ids uuid[] | integer |
| `moderate_report` | p_report uuid, p_action text | void |
| `pause_game` | p_group uuid | void |
| `preview_invitation` | p_code text | jsonb |
| `publish_group` | p_group uuid | void |
| `register_device` | p_token text, p_platform text, p_app_version text | void |
| `remove_member` | p_group uuid, p_user uuid | void |
| `report_content` | p_target_type text, p_target uuid, p_reason text, p_details text | uuid |
| `respond_task` | p_task uuid, p_accept boolean, p_reason text | void |
| `resume_game` | p_group uuid | void |
| `review_task` | p_task uuid, p_approve boolean, p_feedback text | void |
| `revoke_invitation` | p_invitation uuid | void |
| `send_message` | p_conversation uuid, p_body text, p_client_id uuid | jsonb |
| `set_conversation_muted` | p_conversation uuid, p_muted boolean | void |
| `start_game` | p_group uuid | void |
| `submit_guess` | p_round uuid, p_guessed_user uuid | jsonb |
| `submit_task` | p_task uuid, p_note text, p_evidence jsonb | uuid |
| `unregister_device` | p_token text | void |
| `update_group` | p_group uuid, p_name text, p_description text, p_starts_at timestamp with time zone, p_reveal_at timestamp with time zone, p_settings jsonb | void |

## Server-only (service_role / pg_cron)

- `engine_tick()`
- `claim_push_batch(p_limit integer)`
- `complete_push(p_notification uuid, p_status text, p_invalid_tokens text[])`

## Direct table reads used by the app (all filtered by RLS)

- `group_members` + embedded `groups` (my groups), `rounds` (round list), `round_members` + `profiles` (guess candidates)
- `points_ledger` (own rows), `achievement_definitions`, `user_achievements` (own group)
- `profiles` (update own `display_name`, `avatar_path`, `notification_prefs`, `reduce_motion`)
- Realtime streams: `messages` (conversation), `notifications` (own), change feed on `tasks`, `rounds`, `groups` of the current group

## Storage

- `evidence` (private): `<group_id>/<task_id>/<file>`; upload only by the task's receiver while accepted/rejected and the game is active; read only by the two people in the pairing; 20 MB; images, mp4/mov, common audio.
- `avatars` (private): `<user_id>/<file>`; write own folder; read by people who share a group; 2 MB.

## Edge Functions

- `send-push` (cron, header `x-dispatch-secret`): claims queued notifications, sends FCM HTTP v1, removes dead tokens.
- `delete-account` (user JWT): anonymises the profile, then deletes or scrubs the login (see DECISION_REGISTER T-05).

## Notification payload (push)

`{title, body}` + data `{route, kind, notification_id}`. Titles/bodies are generic ("New task from your Chris"). Never an alias→person mapping, evidence, or guess correctness.
## 1.0.3 group deletion and sealed guesses

- `submit_guess_once(p_round uuid, p_guessed_user uuid, p_attempt int)` locks the group and checks the caller. A retry of the same selection and attempt returns the attempt counters. A different selection cannot overwrite a recorded guess. Correctness is never in this response.
- `delete_group(p_group uuid)` requires the current owner and organizer. The transaction locks the group, preserves audit attribution and deletes group-owned rows via foreign keys. Only the original owner can replay a successful deletion. No account deletion is involved.
- The server-only cleanup RPC consumes a single-use ticket before returning paths for deleted groups. Storage deletion is asynchronous and retried. RLS stays enabled.
