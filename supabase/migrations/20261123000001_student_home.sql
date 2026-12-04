-- The student's new home page, /me (Help/12-student-login.md, section 3.2).
-- One read-only function, my_home(), with what the home page needs on top of my_dashboard():
--   to_do        the 3 most urgent Assigned homework (overdue first, then by due date), and how many in all
--   due_week     Assigned homework due from Monday to Sunday of this week (for the dots on the week strip)
--   extras       extra classes that haven't ended, starting in the next 8 days (cancelled ones left out)
--   next_lessons for each class: the next lesson of the plan not yet completed, with its Lesson Tracker date
--   notes        the 2 newest class notes or personal notes the student can see
--   window       the check-in times (minutes before, after, late after), as class_window() gives them
--
-- Security, the same way as the other my_... functions: SECURITY DEFINER and only ever current_student_id()
-- (the child picked in the switcher on a family login). Staff, teachers, students who have left and anyone
-- else get null. No Drive ids, links, codes, other students or internal notes are given out.
-- The homework rule is the one my_dashboard() uses (last 90 days, classes the student is in now), so the
-- numbers on the page always agree with each other. "Today" is the UK date.
--
-- Read only, safe to run twice. Run after 20261122000001_messages.sql. Run on Staging first; on Production at go-live.

create or replace function my_home() returns jsonb
language sql stable security definer set search_path = public set jit = off as $$
  with me as (select current_student_id() as id),
  uk as (select (now() at time zone 'Europe/London')::date as today),
  wk as (select today - (extract(isodow from today)::int - 1) as mon from uk),
  mine as (
    select e.batch_id, e.subject_id from enrolments e
    where e.student_id = (select id from me) and e.ended_on is null
  ),
  hw as (
    select h.id, h.title, sub.name as subject, h.set_on, h.due_on
    from mine e
    join homework_sheets h on h.batch_id = e.batch_id and h.set_on >= current_date - 90
    join subjects sub on sub.id = e.subject_id
    join homework_results r on r.sheet_id = h.id and r.student_id = (select id from me) and r.status = 'pending'
  )
  select case when (select id from me) is null then null else jsonb_build_object(
    'to_do', coalesce((
      select jsonb_agg(jsonb_build_object('sheet_id', x.id, 'title', x.title, 'subject', x.subject, 'due_on', x.due_on,
                                          'overdue', coalesce(x.due_on < (select today from uk), false)) order by x.n)
      from (select hw.*, row_number() over (order by coalesce(hw.due_on < (select today from uk), false) desc, hw.due_on nulls last,
                                                     hw.set_on desc, hw.title) as n
            from hw) x
      where x.n <= 3), '[]'::jsonb),
    'to_do_total', (select count(*) from hw),
    'due_week', coalesce((
      select jsonb_agg(jsonb_build_object('due_on', hw.due_on, 'title', hw.title, 'subject', hw.subject) order by hw.due_on, hw.title)
      from hw, wk where hw.due_on between wk.mon and wk.mon + 6), '[]'::jsonb),
    'extras', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', c.id, 'starts_at', c.starts_at, 'ends_at', c.ends_at, 'length_minutes', c.length_minutes,
               'subject', (select name from subjects where id = c.subject_id), 'teacher', extra_teacher_name(c.teacher_id),
               'kind', c.kind, 'note', case when c.note_for_family then c.note end, 'cancelled', false, 'moved_from', null,
               'opens_at', c.starts_at - make_interval(mins => w.before_minutes),
               'in_window', now() >= c.starts_at - make_interval(mins => w.before_minutes) and now() <= c.ends_at,
               'mark', s.mark, 'mark_source', s.mark_source) order by c.starts_at)
      from extra_class_students s
      join extra_classes c on c.id = s.extra_class_id
      cross join class_window() w
      where s.student_id = (select id from me) and c.cancelled_at is null
        and c.ends_at >= now() and c.starts_at < now() + interval '8 days'), '[]'::jsonb),
    'next_lessons', coalesce((
      select jsonb_agg(n) from (
        select distinct on (b.id) jsonb_build_object(
                 'batch_id', b.id, 'code', l.code, 'name', l.name, 'class_no', l.class_no,
                 'status', coalesce(p.status::text, 'not_started'),
                 'planned_on', (select d.planned_on from batch_class_dates d
                                where d.batch_id = b.id and d.state = 'planned' and l.id = any (d.lesson_ids)
                                order by d.planned_on limit 1)) as n
        from mine e
        join batches b on b.id = e.batch_id and b.closed_on is null
        join lessons l on l.subject_id = b.subject_id and l.year_group = b.year_group and l.active
        left join batch_lessons p on p.batch_id = b.id and p.lesson_id = l.id
        where coalesce(p.status::text, 'not_started') <> 'complete'
        order by b.id, l.term, l.position
      ) y), '[]'::jsonb),
    'notes', coalesce((
      select jsonb_agg(jsonb_build_object('id', x.id, 'title', x.title, 'subject', x.subject, 'created_at', x.created_at,
                                          'for_you', x.for_you) order by x.created_at desc)
      from (select n.id, n.title, sj.name as subject, n.created_at, n.audience = 'students' as for_you
            from class_notes n
            left join batches b on b.id = n.batch_id
            left join subjects sj on sj.id = b.subject_id
            where n.id in (select my_class_note_ids())
            order by n.created_at desc, n.title limit 2) x), '[]'::jsonb),
    'window', (select to_jsonb(w) from class_window() w)
  ) end
$$;

revoke execute on function my_home() from public, anon;
grant execute on function my_home() to authenticated;
