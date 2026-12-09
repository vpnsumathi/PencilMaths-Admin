-- Tips for each area of a revision pack (Help/AI/08-revision-packs.md, section 10).
--
-- Staff press "Write tips with AI" on a pack's page: the AI writes one short tip per area (how to go about it, never an
-- answer). Each tip is a draft until staff tick "Show to student" and save; staff can also write or change tips by hand.
-- Approved tips are printed at the top of each area in the pack's PDF, for staff and for the student.
--
-- Who: the same people who can make the pack (can_make_revision_pack). Students only get approved tips of their own
-- packs, through my_revision_pack_tips (current_student_id()). All writes go through set_revision_pack_tips.
-- Run after AI/20261211000001_student_revision_packs.sql. Staging only. Safe to run twice.

create table if not exists revision_pack_tips (
  pack_id uuid not null references revision_packs(id) on delete cascade,
  area_no smallint not null,
  tip text not null check (length(trim(tip)) between 1 and 300),
  approved boolean not null default false,       -- only approved tips reach the student and the PDF
  source text not null default 'staff' check (source in ('ai', 'staff')),  -- 'ai' until staff change the words
  model text,                                    -- the AI model and prompt that wrote it (for checking later)
  prompt_version text,
  updated_at timestamptz not null default now(),
  updated_by uuid default auth.uid(),
  primary key (pack_id, area_no)
);

alter table revision_pack_tips enable row level security;
drop policy if exists pack_read on revision_pack_tips;
create policy pack_read on revision_pack_tips for select to authenticated using (pack_id in (select id from revision_packs));
revoke all on revision_pack_tips from public, anon, authenticated;
grant select on revision_pack_tips to authenticated;

-- Save the tips of a pack. p_tips: [{area_no, tip, approved}]. An empty tip removes it. Areas not listed are left alone.
-- p_ai: {model, prompt_version} when the AI wrote these tips (then they are saved as drafts, and an approved tip is
-- never replaced); null when staff save the form (a changed tip then counts as staff-written).
create or replace function set_revision_pack_tips(p_pack uuid, p_tips jsonb, p_ai jsonb default null) returns integer
language plpgsql security definer set search_path = public as $$
declare
  st uuid; t jsonb; a smallint; words text; n integer := 0;
begin
  select student_id into st from revision_packs where id = p_pack for update;
  if st is null or not can_make_revision_pack(st) then raise exception 'Not allowed'; end if;
  if jsonb_typeof(coalesce(p_tips, '[]'::jsonb)) <> 'array' then raise exception 'Tips must be a list.'; end if;

  for t in select * from jsonb_array_elements(coalesce(p_tips, '[]'::jsonb)) loop
    a := (t->>'area_no')::smallint;
    if not exists (select 1 from revision_pack_questions q where q.pack_id = p_pack and q.area_no = a) then
      raise exception 'Area % is not in this pack.', a;
    end if;
    words := nullif(regexp_replace(trim(coalesce(t->>'tip', '')), '\s+', ' ', 'g'), '');
    if words is not null and length(words) > 300 then raise exception 'Tip % is too long (300 characters at most).', a; end if;

    if p_ai is not null then
      -- The AI never overwrites a tip staff have approved.
      if words is null or exists (select 1 from revision_pack_tips x where x.pack_id = p_pack and x.area_no = a and x.approved) then
        continue;
      end if;
      insert into revision_pack_tips as x (pack_id, area_no, tip, approved, source, model, prompt_version)
      values (p_pack, a, words, false, 'ai', p_ai->>'model', p_ai->>'prompt_version')
      on conflict (pack_id, area_no) do update set tip = excluded.tip, approved = false, source = 'ai',
        model = excluded.model, prompt_version = excluded.prompt_version, updated_at = now(), updated_by = auth.uid();
    elsif words is null then
      delete from revision_pack_tips where pack_id = p_pack and area_no = a;
    else
      insert into revision_pack_tips as x (pack_id, area_no, tip, approved, source)
      values (p_pack, a, words, coalesce((t->>'approved')::boolean, false), 'staff')
      on conflict (pack_id, area_no) do update set
        approved = excluded.approved,
        source = case when x.tip = excluded.tip then x.source else 'staff' end,
        tip = excluded.tip,
        updated_at = case when x.tip = excluded.tip and x.approved = excluded.approved then x.updated_at else now() end,
        updated_by = case when x.tip = excluded.tip and x.approved = excluded.approved then x.updated_by else auth.uid() end;
    end if;
    n := n + 1;
  end loop;
  return n;
end $$;

-- The approved tips of one of the signed-in student's packs: [{area_no, tip}]. [] when none, or not theirs.
create or replace function my_revision_pack_tips(p_pack uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('area_no', t.area_no, 'tip', t.tip) order by t.area_no), '[]'::jsonb)
  from revision_pack_tips t
  join revision_packs p on p.id = t.pack_id
  where t.pack_id = p_pack and t.approved and p.student_id = current_student_id()
$$;

revoke execute on function set_revision_pack_tips(uuid, jsonb, jsonb), my_revision_pack_tips(uuid) from public, anon;
grant execute on function set_revision_pack_tips(uuid, jsonb, jsonb), my_revision_pack_tips(uuid) to authenticated;
