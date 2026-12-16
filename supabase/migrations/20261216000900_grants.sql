-- CHRISMA CHRIS · 0900 · Privileges. Runs last so it also overrides Supabase's default grants.
-- anon: nothing. authenticated: SELECT through RLS, UPDATE of own profile columns, EXECUTE on the public RPC list.
-- service_role: claim/complete push queue and run the scheduler.

revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;

grant usage on schema public to authenticated;

grant select on public.profiles, public.groups, public.group_settings, public.group_members, public.group_invitations,
  public.join_requests, public.audit_logs, public.rounds, public.round_members, public.assignments, public.secret_identities,
  public.tasks, public.task_submissions, public.task_evidence, public.conversations, public.conversation_members, public.messages,
  public.guesses, public.identity_reveals, public.points_ledger, public.achievement_definitions, public.user_achievements,
  public.notifications, public.reports, public.device_tokens
to authenticated;
grant update (display_name, avatar_path, notification_prefs, reduce_motion) on public.profiles to authenticated;

-- RLS helpers must be executable by the querying role.
grant execute on function public.rls_member(uuid), public.rls_any_member(uuid), public.rls_organizer(uuid), public.rls_shares_group(uuid),
  public.rls_round_member(uuid), public.rls_assignment_visible(uuid), public.rls_is_giver(uuid), public.rls_task_party(uuid),
  public.rls_submission_party(uuid), public.rls_conversation_member(uuid),
  public.storage_can_upload_evidence(text), public.storage_can_read_evidence(text), public.storage_can_read_avatar(text)
to authenticated;

-- Public RPC surface (see documentation/API_CONTRACT.md).
grant execute on function
  public.create_group(text, text, text, timestamptz, timestamptz, jsonb, boolean),
  public.publish_group(uuid),
  public.update_group(uuid, text, text, timestamptz, timestamptz, jsonb),
  public.create_invitation(uuid, timestamptz, int),
  public.revoke_invitation(uuid),
  public.preview_invitation(text),
  public.join_group(text),
  public.decide_join_request(uuid, boolean),
  public.leave_group(uuid),
  public.remove_member(uuid, uuid),
  public.start_game(uuid),
  public.pause_game(uuid),
  public.resume_game(uuid),
  public.end_game_early(uuid),
  public.create_task(uuid, text, text, text, text, text, boolean),
  public.respond_task(uuid, boolean, text),
  public.cancel_task(uuid),
  public.submit_task(uuid, text, jsonb),
  public.review_task(uuid, boolean, text),
  public.submit_guess(uuid, uuid),
  public.send_message(uuid, text, uuid),
  public.mark_conversation_read(uuid),
  public.set_conversation_muted(uuid, boolean),
  public.report_content(text, uuid, text, text),
  public.moderate_report(uuid, text),
  public.list_reports(uuid),
  public.register_device(text, text, text),
  public.unregister_device(text),
  public.mark_notifications_read(uuid[]),
  public.anonymise_my_account(),
  public.get_round_view(uuid, uuid),
  public.get_leaderboard(uuid),
  public.get_reveal(uuid),
  public.get_conversations(uuid),
  public.admin_overview(uuid)
to authenticated;

grant execute on function public.claim_push_batch(int), public.complete_push(uuid, text, text[]), public.engine_tick() to service_role;
