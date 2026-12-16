# Database schema

_Generated from the migrations applied to PostgreSQL 16 (`supabase/tests/local/apply.sh`). Do not edit by hand._

Every table has Row Level Security **enabled and forced**. Clients (role `authenticated`) get SELECT through the policies below and
UPDATE on four own-profile columns; all writes go through the RPCs in API_CONTRACT.md. `anon` has no access.

## `achievement_definitions`
| column | type | null | default |
|---|---|---|---|
| id | text |  |  |
| name | text |  |  |
| description | text |  |  |
| icon | text |  |  |
| sort_order | integer |  | 0 |

Client access (RLS): **achievement_definitions_read** SELECT where `true`

## `alias_words`
| column | type | null | default |
|---|---|---|---|
| kind | text |  |  |
| word | text |  |  |

Constraints: `CHECK ((kind = ANY (ARRAY['adjective'::text, 'noun'::text])))`; `CHECK ((word ~ '^[A-Z][a-z]+$'::text))`

Client access (RLS): none (server-only)

## `assignments`
| column | type | null | default |
|---|---|---|---|
| id | uuid |  | gen_random_uuid() |
| group_id | uuid |  |  |
| round_id | uuid |  |  |
| giver_id | uuid |  |  |
| receiver_id | uuid |  |  |
| status | text |  | 'active'::text |
| created_at | timestamp with time zone |  | now() |

Constraints: `CHECK ((giver_id <> receiver_id))`; `CHECK ((status = ANY (ARRAY['active'::text, 'void'::text])))`; `FOREIGN KEY (giver_id) REFERENCES profiles(id) ON DELETE CASCADE`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`; `FOREIGN KEY (receiver_id) REFERENCES profiles(id) ON DELETE CASCADE`; `FOREIGN KEY (round_id) REFERENCES rounds(id) ON DELETE CASCADE`; `UNIQUE (round_id, giver_id)`; `UNIQUE (round_id, receiver_id)`

Indexes: `assignments_round_id_giver_id_key ON public.assignments USING btree (round_id, giver_id)`; `assignments_round_id_receiver_id_key ON public.assignments USING btree (round_id, receiver_id)`; `assignments_no_repeat ON public.assignments USING btree (group_id, giver_id, receiver_id)`; `assignments_receiver_idx ON public.assignments USING btree (receiver_id, round_id)`

Client access (RLS): **assignments_read** SELECT where `rls_assignment_visible(id)`

## `audit_logs`
| column | type | null | default |
|---|---|---|---|
| id | bigint |  |  |
| group_id | uuid | yes |  |
| actor_id | uuid | yes |  |
| action | text |  |  |
| details | jsonb |  | '{}'::jsonb |
| created_at | timestamp with time zone |  | now() |

Constraints: `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`

Indexes: `audit_logs_group_idx ON public.audit_logs USING btree (group_id, created_at DESC)`

Client access (RLS): **audit_logs_read** SELECT where `rls_organizer(group_id)`

## `conversation_members`
| column | type | null | default |
|---|---|---|---|
| conversation_id | uuid |  |  |
| user_id | uuid |  |  |
| role | text |  |  |
| last_read_at | timestamp with time zone | yes |  |
| muted | boolean |  | false |

Constraints: `CHECK ((role = ANY (ARRAY['chris'::text, 'child'::text, 'member'::text])))`; `FOREIGN KEY (conversation_id) REFERENCES conversations(id) ON DELETE CASCADE`; `FOREIGN KEY (user_id) REFERENCES profiles(id) ON DELETE CASCADE`

Indexes: `conversation_members_user_idx ON public.conversation_members USING btree (user_id)`

Client access (RLS): **conversation_members_read** SELECT where `(user_id = ( SELECT auth.uid() AS uid))`

## `conversations`
| column | type | null | default |
|---|---|---|---|
| id | uuid |  | gen_random_uuid() |
| group_id | uuid |  |  |
| kind | text |  |  |
| assignment_id | uuid | yes |  |
| created_at | timestamp with time zone |  | now() |

Constraints: `CHECK (((kind = 'pair'::text) = (assignment_id IS NOT NULL)))`; `CHECK ((kind = ANY (ARRAY['pair'::text, 'group'::text])))`; `FOREIGN KEY (assignment_id) REFERENCES assignments(id) ON DELETE CASCADE`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`; `UNIQUE (assignment_id)`

Indexes: `conversations_assignment_id_key ON public.conversations USING btree (assignment_id)`; `one_group_chat ON public.conversations USING btree (group_id) WHERE (kind = 'group'::text)`

Client access (RLS): **conversations_read** SELECT where `rls_conversation_member(id)`

## `device_tokens`
| column | type | null | default |
|---|---|---|---|
| token | text |  |  |
| user_id | uuid |  |  |
| platform | text |  | 'android'::text |
| app_version | text | yes |  |
| updated_at | timestamp with time zone |  | now() |

Constraints: `CHECK ((platform = ANY (ARRAY['android'::text, 'ios'::text, 'web'::text])))`; `CHECK (((char_length(token) >= 20) AND (char_length(token) <= 4096)))`; `FOREIGN KEY (user_id) REFERENCES profiles(id) ON DELETE CASCADE`

Indexes: `device_tokens_user_idx ON public.device_tokens USING btree (user_id)`

Client access (RLS): **device_tokens_read** SELECT where `(user_id = ( SELECT auth.uid() AS uid))`

## `engine_config`
| column | type | null | default |
|---|---|---|---|
| id | boolean |  | true |
| allow_time_override | boolean |  | false |
| min_participants | integer |  | 3 |
| max_participants | integer |  | 60 |
| max_evidence_bytes | bigint |  | 20971520 |
| message_max_length | integer |  | 1000 |
| updated_at | timestamp with time zone |  | now() |

Constraints: `CHECK (id)`; `CHECK (((max_participants >= 3) AND (max_participants <= 200)))`; `CHECK ((min_participants >= 3))`

Client access (RLS): none (server-only)

## `group_invitations`
| column | type | null | default |
|---|---|---|---|
| id | uuid |  | gen_random_uuid() |
| group_id | uuid |  |  |
| code | text |  |  |
| created_by | uuid |  |  |
| expires_at | timestamp with time zone | yes |  |
| revoked_at | timestamp with time zone | yes |  |
| max_uses | integer | yes |  |
| uses | integer |  | 0 |
| created_at | timestamp with time zone |  | now() |

Constraints: `CHECK ((code ~ '^[A-Z0-9]{4}-[0-9]{4}$'::text))`; `CHECK (((max_uses IS NULL) OR (max_uses > 0)))`; `FOREIGN KEY (created_by) REFERENCES profiles(id)`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`; `UNIQUE (code)`

Indexes: `group_invitations_code_key ON public.group_invitations USING btree (code)`; `group_invitations_group_idx ON public.group_invitations USING btree (group_id)`

Client access (RLS): **group_invitations_read** SELECT where `rls_organizer(group_id)`

## `group_members`
| column | type | null | default |
|---|---|---|---|
| group_id | uuid |  |  |
| user_id | uuid |  |  |
| role | text |  | 'participant'::text |
| status | text |  | 'active'::text |
| joined_at | timestamp with time zone |  | now() |
| left_at | timestamp with time zone | yes |  |

Constraints: `CHECK ((role = ANY (ARRAY['organizer'::text, 'participant'::text])))`; `CHECK ((status = ANY (ARRAY['active'::text, 'removed'::text, 'left'::text])))`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`; `FOREIGN KEY (user_id) REFERENCES profiles(id) ON DELETE CASCADE`

Indexes: `group_members_user_idx ON public.group_members USING btree (user_id) WHERE (status = 'active'::text)`; `one_organizer_per_group ON public.group_members USING btree (group_id) WHERE (role = 'organizer'::text)`

Client access (RLS): **group_members_read** SELECT where `rls_any_member(group_id)`

## `group_settings`
| column | type | null | default |
|---|---|---|---|
| group_id | uuid |  |  |
| round_hours | integer |  | 24 |
| task_limit | integer | yes |  |
| reveal_policy | text |  | 'task_optional'::text |
| points_task | integer |  | 10 |
| points_guess | integer |  | 5 |
| guess_attempts | integer |  | 1 |
| guessing_enabled | boolean |  | true |
| leaderboard_enabled | boolean |  | true |
| requires_approval | boolean |  | true |
| review_after_deadline | boolean |  | true |
| final_history_visibility | text |  | 'involved'::text |
| achievements_enabled | boolean |  | false |
| updated_at | timestamp with time zone |  | now() |
| round_count | integer |  | 5 |

Constraints: `CHECK ((final_history_visibility = ANY (ARRAY['involved'::text, 'group'::text])))`; `CHECK (((guess_attempts >= 1) AND (guess_attempts <= 3)))`; `CHECK (((points_guess >= 0) AND (points_guess <= 100)))`; `CHECK (((points_task >= 0) AND (points_task <= 100)))`; `CHECK ((reveal_policy = ANY (ARRAY['task_optional'::text, 'grand_only'::text])))`; `CHECK (((round_count >= 1) AND (round_count <= 49)))`; `CHECK (((round_hours >= 1) AND (round_hours <= 168)))`; `CHECK (((task_limit IS NULL) OR ((task_limit >= 1) AND (task_limit <= 20))))`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`

Client access (RLS): **group_settings_read** SELECT where `rls_any_member(group_id)`

## `groups`
| column | type | null | default |
|---|---|---|---|
| id | uuid |  | gen_random_uuid() |
| name | text |  |  |
| description | text | yes |  |
| organizer_id | uuid |  |  |
| timezone | text |  | 'Asia/Kolkata'::text |
| status | text |  | 'scheduled'::text |
| starts_at | timestamp with time zone |  |  |
| ends_at | timestamp with time zone |  |  |
| reveal_at | timestamp with time zone |  |  |
| paused_at | timestamp with time zone | yes |  |
| results_ready | boolean |  | false |
| created_at | timestamp with time zone |  | now() |
| updated_at | timestamp with time zone |  | now() |

Constraints: `CHECK ((ends_at > starts_at))`; `CHECK ((reveal_at >= ends_at))`; `CHECK (((description IS NULL) OR (char_length(description) <= 280)))`; `CHECK (((char_length(btrim(name)) >= 3) AND (char_length(btrim(name)) <= 60)))`; `CHECK ((status = ANY (ARRAY['draft'::text, 'scheduled'::text, 'active'::text, 'paused'::text, 'ended'::text, 'revealed'::text])))`; `CHECK (((char_length(timezone) >= 3) AND (char_length(timezone) <= 64)))`; `FOREIGN KEY (organizer_id) REFERENCES profiles(id)`

Indexes: `groups_status_idx ON public.groups USING btree (status, starts_at)`

Client access (RLS): **groups_read** SELECT where `rls_any_member(id)`

## `guesses`
| column | type | null | default |
|---|---|---|---|
| id | uuid |  | gen_random_uuid() |
| group_id | uuid |  |  |
| round_id | uuid |  |  |
| guesser_id | uuid |  |  |
| guessed_user_id | uuid |  |  |
| attempt_no | integer |  |  |
| is_correct | boolean | yes |  |
| evaluated_at | timestamp with time zone | yes |  |
| created_at | timestamp with time zone |  | now() |

Constraints: `CHECK (((attempt_no >= 1) AND (attempt_no <= 3)))`; `CHECK ((guesser_id <> guessed_user_id))`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`; `FOREIGN KEY (guessed_user_id) REFERENCES profiles(id) ON DELETE CASCADE`; `FOREIGN KEY (guesser_id) REFERENCES profiles(id) ON DELETE CASCADE`; `FOREIGN KEY (round_id) REFERENCES rounds(id) ON DELETE CASCADE`; `UNIQUE (round_id, guesser_id, attempt_no)`

Indexes: `guesses_round_id_guesser_id_attempt_no_key ON public.guesses USING btree (round_id, guesser_id, attempt_no)`; `guesses_round_guesser_idx ON public.guesses USING btree (round_id, guesser_id, attempt_no DESC)`

Client access (RLS): **guesses_read** SELECT where `(guesser_id = ( SELECT auth.uid() AS uid))`

## `identity_reveals`
| column | type | null | default |
|---|---|---|---|
| id | uuid |  | gen_random_uuid() |
| group_id | uuid |  |  |
| assignment_id | uuid |  |  |
| receiver_id | uuid |  |  |
| kind | text |  |  |
| revealed_at | timestamp with time zone |  | now() |

Constraints: `CHECK ((kind = ANY (ARRAY['task'::text, 'grand'::text])))`; `FOREIGN KEY (assignment_id) REFERENCES assignments(id) ON DELETE CASCADE`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`; `FOREIGN KEY (receiver_id) REFERENCES profiles(id) ON DELETE CASCADE`; `UNIQUE (assignment_id)`

Indexes: `identity_reveals_assignment_id_key ON public.identity_reveals USING btree (assignment_id)`

Client access (RLS): **identity_reveals_read** SELECT where `((receiver_id = ( SELECT auth.uid() AS uid)) OR rls_is_giver(assignment_id))`

## `join_requests`
| column | type | null | default |
|---|---|---|---|
| id | uuid |  | gen_random_uuid() |
| group_id | uuid |  |  |
| user_id | uuid |  |  |
| status | text |  | 'pending'::text |
| created_at | timestamp with time zone |  | now() |
| decided_at | timestamp with time zone | yes |  |
| decided_by | uuid | yes |  |

Constraints: `CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'declined'::text, 'cancelled'::text])))`; `FOREIGN KEY (decided_by) REFERENCES profiles(id)`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`; `FOREIGN KEY (user_id) REFERENCES profiles(id) ON DELETE CASCADE`

Indexes: `join_requests_one_pending ON public.join_requests USING btree (group_id, user_id) WHERE (status = 'pending'::text)`

Client access (RLS): **join_requests_read** SELECT where `((user_id = ( SELECT auth.uid() AS uid)) OR rls_organizer(group_id))`

## `message_authors`
| column | type | null | default |
|---|---|---|---|
| message_id | uuid |  |  |
| author_id | uuid |  |  |

Constraints: `FOREIGN KEY (author_id) REFERENCES profiles(id) ON DELETE CASCADE`; `FOREIGN KEY (message_id) REFERENCES messages(id) ON DELETE CASCADE`

Client access (RLS): none (server-only)

## `messages`
| column | type | null | default |
|---|---|---|---|
| id | uuid |  | gen_random_uuid() |
| conversation_id | uuid |  |  |
| group_id | uuid |  |  |
| sender_role | text |  |  |
| sender_id | uuid | yes |  |
| body | text |  |  |
| client_id | uuid | yes |  |
| hidden_at | timestamp with time zone | yes |  |
| created_at | timestamp with time zone |  | now() |

Constraints: `CHECK (((char_length(body) >= 1) AND (char_length(body) <= 2000)))`; `CHECK (((sender_role <> ALL (ARRAY['chris'::text, 'child'::text])) OR (sender_id IS NULL)))`; `CHECK ((sender_role = ANY (ARRAY['chris'::text, 'child'::text, 'member'::text, 'system'::text])))`; `FOREIGN KEY (conversation_id) REFERENCES conversations(id) ON DELETE CASCADE`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`; `FOREIGN KEY (sender_id) REFERENCES profiles(id) ON DELETE SET NULL`; `UNIQUE (conversation_id, client_id)`

Indexes: `messages_conversation_id_client_id_key ON public.messages USING btree (conversation_id, client_id)`; `messages_conversation_idx ON public.messages USING btree (conversation_id, created_at)`

Client access (RLS): **messages_read** SELECT where `rls_conversation_member(conversation_id)`

## `notifications`
| column | type | null | default |
|---|---|---|---|
| id | uuid |  | gen_random_uuid() |
| user_id | uuid |  |  |
| group_id | uuid | yes |  |
| kind | text |  |  |
| title | text |  |  |
| body | text |  |  |
| route | text | yes |  |
| push_status | text |  | 'pending'::text |
| push_attempts | integer |  | 0 |
| dedupe_key | text | yes |  |
| read_at | timestamp with time zone | yes |  |
| created_at | timestamp with time zone |  | now() |

Constraints: `CHECK ((char_length(body) <= 200))`; `CHECK ((kind = ANY (ARRAY['round_started'::text, 'round_ending'::text, 'task_received'::text, 'task_updated'::text, 'task_reviewed'::text, '`; `CHECK ((push_status = ANY (ARRAY['pending'::text, 'sending'::text, 'sent'::text, 'failed'::text, 'skipped'::text])))`; `CHECK ((char_length(title) <= 80))`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`; `FOREIGN KEY (user_id) REFERENCES profiles(id) ON DELETE CASCADE`; `UNIQUE (user_id, dedupe_key)`

Indexes: `notifications_user_id_dedupe_key_key ON public.notifications USING btree (user_id, dedupe_key)`; `notifications_user_idx ON public.notifications USING btree (user_id, created_at DESC)`; `notifications_push_idx ON public.notifications USING btree (push_status, created_at) WHERE (push_status = ANY (ARRAY['pe`

Client access (RLS): **notifications_read** SELECT where `(user_id = ( SELECT auth.uid() AS uid))`

## `points_ledger`
| column | type | null | default |
|---|---|---|---|
| id | bigint |  |  |
| group_id | uuid |  |  |
| user_id | uuid |  |  |
| points | integer |  |  |
| reason | text |  |  |
| source_type | text |  |  |
| source_id | uuid |  |  |
| created_at | timestamp with time zone |  | now() |

Constraints: `CHECK (((points >= '-1000'::integer) AND (points <= 1000)))`; `CHECK ((reason = ANY (ARRAY['task_approved'::text, 'correct_guess'::text, 'adjustment'::text])))`; `CHECK ((source_type = ANY (ARRAY['task'::text, 'guess'::text, 'admin'::text])))`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`; `FOREIGN KEY (user_id) REFERENCES profiles(id) ON DELETE CASCADE`; `UNIQUE (source_type, source_id, user_id)`

Indexes: `points_ledger_source_type_source_id_user_id_key ON public.points_ledger USING btree (source_type, source_id, user_id)`; `points_ledger_group_idx ON public.points_ledger USING btree (group_id, user_id)`

Client access (RLS): **points_ledger_read** SELECT where `(user_id = ( SELECT auth.uid() AS uid))`

## `profiles`
| column | type | null | default |
|---|---|---|---|
| id | uuid |  |  |
| display_name | text |  |  |
| avatar_path | text | yes |  |
| notification_prefs | jsonb |  | '{"task": true, "round": true, "reveal": true, "message": tr |
| reduce_motion | boolean |  | false |
| deleted_at | timestamp with time zone | yes |  |
| created_at | timestamp with time zone |  | now() |
| updated_at | timestamp with time zone |  | now() |

Constraints: `CHECK (((char_length(btrim(display_name)) >= 2) AND (char_length(btrim(display_name)) <= 40)))`; `FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE RESTRICT`

Client access (RLS): **profiles_read** SELECT where `((id = ( SELECT auth.uid() AS uid)) OR rls_shares_group(id))`; **profiles_update_own** UPDATE where `(id = ( SELECT auth.uid() AS uid))`

## `reports`
| column | type | null | default |
|---|---|---|---|
| id | uuid |  | gen_random_uuid() |
| group_id | uuid |  |  |
| reporter_id | uuid |  |  |
| target_type | text |  |  |
| target_id | uuid |  |  |
| reason | text |  |  |
| details | text | yes |  |
| content_snapshot | text | yes |  |
| status | text |  | 'open'::text |
| action | text | yes |  |
| resolved_by | uuid | yes |  |
| resolved_at | timestamp with time zone | yes |  |
| created_at | timestamp with time zone |  | now() |

Constraints: `CHECK ((action = ANY (ARRAY['hide_content'::text, 'warn_author'::text])))`; `CHECK (((details IS NULL) OR (char_length(details) <= 500)))`; `CHECK ((reason = ANY (ARRAY['unsafe'::text, 'harassment'::text, 'inappropriate'::text, 'spam'::text, 'other'::text])))`; `CHECK ((status = ANY (ARRAY['open'::text, 'dismissed'::text, 'actioned'::text])))`; `CHECK ((target_type = ANY (ARRAY['message'::text, 'task'::text, 'submission'::text])))`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`; `FOREIGN KEY (reporter_id) REFERENCES profiles(id) ON DELETE CASCADE`; `FOREIGN KEY (resolved_by) REFERENCES profiles(id)`; `UNIQUE (reporter_id, target_type, target_id)`

Indexes: `reports_reporter_id_target_type_target_id_key ON public.reports USING btree (reporter_id, target_type, target_id)`; `reports_group_idx ON public.reports USING btree (group_id, status)`

Client access (RLS): **reports_read** SELECT where `(reporter_id = ( SELECT auth.uid() AS uid))`

## `round_members`
| column | type | null | default |
|---|---|---|---|
| round_id | uuid |  |  |
| user_id | uuid |  |  |
| active | boolean |  | true |

Constraints: `FOREIGN KEY (round_id) REFERENCES rounds(id) ON DELETE CASCADE`; `FOREIGN KEY (user_id) REFERENCES profiles(id) ON DELETE CASCADE`

Client access (RLS): **round_members_read** SELECT where `rls_round_member(round_id)`

## `rounds`
| column | type | null | default |
|---|---|---|---|
| id | uuid |  | gen_random_uuid() |
| group_id | uuid |  |  |
| round_no | integer |  |  |
| status | text |  | 'scheduled'::text |
| starts_at | timestamp with time zone |  |  |
| ends_at | timestamp with time zone |  |  |
| opened_at | timestamp with time zone | yes |  |
| closed_at | timestamp with time zone | yes |  |

Constraints: `CHECK ((ends_at > starts_at))`; `CHECK ((round_no >= 1))`; `CHECK ((status = ANY (ARRAY['scheduled'::text, 'active'::text, 'paused'::text, 'closed'::text])))`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`; `UNIQUE (group_id, round_no)`

Indexes: `rounds_group_id_round_no_key ON public.rounds USING btree (group_id, round_no)`; `rounds_due_idx ON public.rounds USING btree (status, starts_at, ends_at)`

Client access (RLS): **rounds_read** SELECT where `rls_any_member(group_id)`

## `scheduled_jobs`
| column | type | null | default |
|---|---|---|---|
| id | bigint |  |  |
| job | text |  |  |
| group_id | uuid | yes |  |
| ref_id | uuid | yes |  |
| status | text |  |  |
| details | jsonb |  | '{}'::jsonb |
| ran_at | timestamp with time zone |  | now() |

Constraints: `CHECK ((status = ANY (ARRAY['done'::text, 'skipped'::text, 'failed'::text])))`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`

Indexes: `scheduled_jobs_once ON public.scheduled_jobs USING btree (job, ref_id) WHERE ((status = 'done'::text) AND (ref_id IS NOT`

Client access (RLS): none (server-only)

## `secret_identities`
| column | type | null | default |
|---|---|---|---|
| id | uuid |  | gen_random_uuid() |
| group_id | uuid |  |  |
| round_id | uuid |  |  |
| assignment_id | uuid |  |  |
| user_id | uuid |  |  |
| alias | text |  |  |

Constraints: `CHECK (((char_length(alias) >= 3) AND (char_length(alias) <= 40)))`; `FOREIGN KEY (assignment_id) REFERENCES assignments(id) ON DELETE CASCADE`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`; `FOREIGN KEY (round_id) REFERENCES rounds(id) ON DELETE CASCADE`; `FOREIGN KEY (user_id) REFERENCES profiles(id) ON DELETE CASCADE`; `UNIQUE (assignment_id)`; `UNIQUE (group_id, alias)`; `UNIQUE (round_id, user_id)`

Indexes: `secret_identities_assignment_id_key ON public.secret_identities USING btree (assignment_id)`; `secret_identities_group_id_alias_key ON public.secret_identities USING btree (group_id, alias)`; `secret_identities_round_id_user_id_key ON public.secret_identities USING btree (round_id, user_id)`

Client access (RLS): **secret_identities_read** SELECT where `rls_assignment_visible(assignment_id)`

## `task_evidence`
| column | type | null | default |
|---|---|---|---|
| id | uuid |  | gen_random_uuid() |
| submission_id | uuid |  |  |
| kind | text |  |  |
| storage_path | text | yes |  |
| mime_type | text | yes |  |
| bytes | bigint | yes |  |
| created_at | timestamp with time zone |  | now() |

Constraints: `CHECK (((bytes IS NULL) OR (bytes >= 0)))`; `CHECK ((kind = ANY (ARRAY['photo'::text, 'video'::text, 'voice'::text, 'text'::text])))`; `CHECK (((storage_path IS NULL) OR (storage_path ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[A-Za-z0-9._-]{1,120}$'::text)))`; `FOREIGN KEY (submission_id) REFERENCES task_submissions(id) ON DELETE CASCADE`

Indexes: `task_evidence_submission_idx ON public.task_evidence USING btree (submission_id)`

Client access (RLS): **task_evidence_read** SELECT where `rls_submission_party(submission_id)`

## `task_submissions`
| column | type | null | default |
|---|---|---|---|
| id | uuid |  | gen_random_uuid() |
| task_id | uuid |  |  |
| submitted_by | uuid |  |  |
| attempt_no | integer |  |  |
| note | text | yes |  |
| status | text |  | 'pending'::text |
| created_at | timestamp with time zone |  | now() |

Constraints: `CHECK (((attempt_no >= 1) AND (attempt_no <= 5)))`; `CHECK (((note IS NULL) OR (char_length(note) <= 1000)))`; `CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])))`; `FOREIGN KEY (submitted_by) REFERENCES profiles(id) ON DELETE CASCADE`; `FOREIGN KEY (task_id) REFERENCES tasks(id) ON DELETE CASCADE`; `UNIQUE (task_id, attempt_no)`

Indexes: `task_submissions_task_id_attempt_no_key ON public.task_submissions USING btree (task_id, attempt_no)`

Client access (RLS): **task_submissions_read** SELECT where `rls_task_party(task_id)`

## `tasks`
| column | type | null | default |
|---|---|---|---|
| id | uuid |  | gen_random_uuid() |
| group_id | uuid |  |  |
| round_id | uuid |  |  |
| assignment_id | uuid |  |  |
| receiver_id | uuid |  |  |
| title | text |  |  |
| instructions | text |  |  |
| category | text |  |  |
| evidence_type | text |  |  |
| recommendation_id | text | yes |  |
| reveals_identity | boolean |  | false |
| status | text |  | 'sent'::text |
| decline_reason | text | yes |  |
| feedback | text | yes |  |
| hidden_at | timestamp with time zone | yes |  |
| created_at | timestamp with time zone |  | now() |
| responded_at | timestamp with time zone | yes |  |
| submitted_at | timestamp with time zone | yes |  |
| reviewed_at | timestamp with time zone | yes |  |
| updated_at | timestamp with time zone |  | now() |

Constraints: `CHECK (((decline_reason IS NULL) OR (char_length(decline_reason) <= 280)))`; `CHECK ((evidence_type = ANY (ARRAY['photo'::text, 'video'::text, 'voice'::text, 'text'::text])))`; `CHECK (((feedback IS NULL) OR (char_length(feedback) <= 280)))`; `CHECK (((char_length(btrim(instructions)) >= 3) AND (char_length(btrim(instructions)) <= 600)))`; `CHECK ((status = ANY (ARRAY['sent'::text, 'accepted'::text, 'declined'::text, 'cancelled'::text, 'submitted'::text, 'approved'::text, 'rejec`; `CHECK (((char_length(btrim(title)) >= 3) AND (char_length(btrim(title)) <= 80)))`; `FOREIGN KEY (assignment_id) REFERENCES assignments(id) ON DELETE CASCADE`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`; `FOREIGN KEY (receiver_id) REFERENCES profiles(id) ON DELETE CASCADE`; `FOREIGN KEY (round_id) REFERENCES rounds(id) ON DELETE CASCADE`

Indexes: `tasks_assignment_idx ON public.tasks USING btree (assignment_id, status)`; `tasks_receiver_idx ON public.tasks USING btree (receiver_id, round_id)`

Client access (RLS): **tasks_read** SELECT where `((receiver_id = ( SELECT auth.uid() AS uid)) OR rls_is_giver(assignment_id))`

## `user_achievements`
| column | type | null | default |
|---|---|---|---|
| group_id | uuid |  |  |
| user_id | uuid |  |  |
| achievement_id | text |  |  |
| awarded_at | timestamp with time zone |  | now() |

Constraints: `FOREIGN KEY (achievement_id) REFERENCES achievement_definitions(id)`; `FOREIGN KEY (group_id) REFERENCES groups(id) ON DELETE CASCADE`; `FOREIGN KEY (user_id) REFERENCES profiles(id) ON DELETE CASCADE`

Client access (RLS): **user_achievements_read** SELECT where `rls_any_member(group_id)`
