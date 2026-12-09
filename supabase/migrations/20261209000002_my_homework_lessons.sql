-- My homework (student and family logins): the Lesson library module and lesson of each homework, so the page can
-- offer Module and Lesson filters on the Assigned, Submitted and Corrected tabs (guide 12 §3.3).
-- New function only: my_homework() and every other function are unchanged. Homework that is not from the Lesson
-- library has no row here (the page lists it as "Other homework").
-- Same homework as My homework: given to the child, set in the last 90 days, in a class they are still in.
-- Run after 20261128000001_mark_checks.sql. To remove: drop function if exists my_homework_lessons();

create or replace function my_homework_lessons() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'sheet_id', h.id, 'subject', sub.name, 'module', l.module,
           'lesson_code', l.code, 'lesson', l.name, 'term', l.term, 'position', l.position
         ) order by sub.name, l.year_group, l.term, l.position), '[]'::jsonb)
  from homework_results r
  join homework_sheets h on h.id = r.sheet_id
  join lesson_homework lh on lh.id = h.lesson_homework_id
  join lessons l on l.id = lh.lesson_id
  join subjects sub on sub.id = l.subject_id
  where r.student_id = current_student_id()
    and h.set_on >= current_date - 90
    and exists (select 1 from enrolments e
                where e.student_id = r.student_id and e.batch_id = h.batch_id and e.ended_on is null)
$$;

revoke execute on function my_homework_lessons() from public, anon;
grant execute on function my_homework_lessons() to authenticated;
