-- Retire the old curriculum topics (audit R14, guide 32). Every class's lesson plan is now its subject and year in
-- the Lesson library (with the Lesson Tracker's dates on top).
--
-- 1. New batches no longer get a copy of the subject's curriculum topics (the trigger that copied them is removed).
-- 2. The two functions only the topics screens used are removed: complete_topic and move_curriculum_topic.
-- 3. The Batches list's "Lesson plan" column now counts Lesson library lessons completed (it counted topics, which
--    classes on the Lesson library never moved on). Column names stay topics_done / topics_total so the app works
--    before and after this script.
-- 4. The student's "Topic now" (my_dashboard) is the Lesson library lesson the class is on, for the same reason.
--
-- Kept, read-only from the app: the curriculum_topics and batch_topics tables and their rows, and the topic each old
-- homework or class note was for (homework_sheets.topic_id, class_notes.topic_id), so history still shows it.
--
-- Staging first. Production: after 20261126000001_teacher_files_checked.sql (needs 20261119000001_lesson_tracker.sql
-- for lessons.active). Safe to run twice.

-- 1.
drop trigger if exists batches_seed_topics on batches;
drop function if exists seed_batch_topics();

-- 2.
drop function if exists complete_topic(uuid, uuid, jsonb);
drop function if exists move_curriculum_topic(uuid, text);

-- 3.
create or replace view batch_list with (security_invoker = true) as
with members as (
  select e.batch_id, count(*) as member_count,
    string_agg(st.first_name || coalesce(' ' || nullif(left(st.last_name, 1), '') || '.', ''), ', ' order by st.first_name) as members
  from enrolments e join students st on st.id = e.student_id where e.ended_on is null group by e.batch_id),
slots as (
  select batch_id, string_agg((array['Mon','Tue','Wed','Thu','Fri','Sat','Sun'])[weekday] || ' ' || to_char(start_time, 'HH24:MI'), ', ' order by weekday) as schedule
  from batch_slots group by batch_id),
-- Lessons in the batch's Lesson library plan, and how many the batch has completed.
plan as (
  select b.id as batch_id, count(*) filter (where bl.status = 'complete') as topics_done, count(*) as topics_total
  from batches b
  join lessons l on l.subject_id = b.subject_id and l.year_group = b.year_group and l.active
  left join batch_lessons bl on bl.batch_id = b.id and bl.lesson_id = l.id
  group by b.id),
classes as (select batch_id, max(class_date) as last_class_on from class_sessions group by batch_id),
marking as (
  select h.batch_id, count(*) as to_mark from homework_results r join homework_sheets h on h.id = r.sheet_id
  where r.status = 'received' group by h.batch_id)
select b.id, b.code, b.subject_id, sub.name as subject, b.year_group, b.teacher_id,
  t.first_name || ' ' || t.last_name as teacher, b.capacity, b.started_on, b.closed_on,
  coalesce(m.member_count, 0) as member_count, m.members, sl.schedule,
  coalesce(tp.topics_done, 0) as topics_done, coalesce(tp.topics_total, 0) as topics_total,
  c.last_class_on, coalesce(mk.to_mark, 0) as to_mark, b.name, b.created_at, b.updated_at
from batches b
join subjects sub on sub.id = b.subject_id
left join teachers t on t.id = b.teacher_id
left join members m on m.batch_id = b.id
left join slots sl on sl.batch_id = b.id
left join plan tp on tp.batch_id = b.id
left join classes c on c.batch_id = b.id
left join marking mk on mk.batch_id = b.id;

-- 4. Same as in 20261111000001_class_link_attendance.sql, except 'topic' and 'topic_started'.
create or replace function my_dashboard() returns jsonb
language sql stable security definer set search_path = public as $$
  with me as (select * from students where id = current_student_id()),
  -- Homework from the last 90 days given to the student, in the classes they are in now (same rule as My homework).
  hw as (
    select h.id, h.title, sub.name as subject, h.batch_id, h.due_on, h.max_mark,
           r.status::text as status, r.mark, r.marked_on
    from me
    join enrolments e on e.student_id = me.id and e.ended_on is null
    join homework_sheets h on h.batch_id = e.batch_id and h.set_on >= current_date - 90
    join subjects sub on sub.id = e.subject_id
    join homework_results r on r.sheet_id = h.id and r.student_id = me.id   -- given to this student
  )
  select jsonb_build_object(
    'first_name', me.first_name,
    'last_name', me.last_name,
    'code', me.code,
    'year_group', me.year_group,
    'school', me.school,
    -- The check-in times around each class (minutes before, after, and late after), for the words by Join class.
    'class_window', (select to_jsonb(w) from class_window() w),
    'classes', coalesce((
      select jsonb_agg(jsonb_build_object(
        'subject', sub.name,
        'batch_id', b.id,
        'batch_code', b.code,
        'teacher', nullif(concat_ws(' ', t.first_name, t.last_name), ''),
        'class_year', b.year_group,
        'started_on', e.started_on,
        'times', coalesce((select jsonb_agg(jsonb_build_object('weekday', bs.weekday, 'start_time', bs.start_time)
                                            order by bs.weekday, bs.start_time)
                           from batch_slots bs where bs.batch_id = b.id), '[]'::jsonb),
        'to_do', (select count(*) from hw where hw.batch_id = b.id and hw.status = 'pending'),
        'marked', (select count(*) from hw where hw.batch_id = b.id and hw.status = 'marked'),
        -- The Lesson library lesson the class is on: the first In progress, otherwise the next one not completed
        -- (was the old curriculum topics, which classes on the Lesson library never moved on; guide 32, R14).
        'topic', (select l.name from lessons l
                  left join batch_lessons bl on bl.batch_id = b.id and bl.lesson_id = l.id
                  where l.subject_id = b.subject_id and l.year_group = b.year_group and l.active
                    and bl.status is distinct from 'complete'
                  order by (bl.status = 'in_progress') desc nulls last, l.term, l.position limit 1),
        'topic_started', exists (select 1 from batch_lessons bl where bl.batch_id = b.id and bl.status = 'in_progress'),
        -- "Join class" shows when the open batch has a link. Attendance: the last 12 weeks in this batch.
        'has_class_link', coalesce(b.class_link is not null and b.closed_on is null, false),
        'attendance', case when b.id is null then null else attendance_totals(me.id, b.id) end
      ) order by sub.sort, sub.name)
      from enrolments e
      join subjects sub on sub.id = e.subject_id
      left join batches b on b.id = e.batch_id
      left join teachers t on t.id = e.teacher_id
      where e.student_id = me.id and e.ended_on is null
    ), '[]'::jsonb),
    'homework', jsonb_build_object(
      'to_do', (select count(*) from hw where status = 'pending'),
      'overdue', (select count(*) from hw where status = 'pending' and due_on < current_date),
      'handed_in', (select count(*) from hw where status = 'received'),
      'recently_marked', coalesce((
        select jsonb_agg(x order by x.marked_on desc)
        from (select title, subject, mark, max_mark, marked_on from hw
              where status = 'marked' and marked_on >= current_date - 14
              order by marked_on desc limit 3) x
      ), '[]'::jsonb)
    )
  )
  from me
$$;

