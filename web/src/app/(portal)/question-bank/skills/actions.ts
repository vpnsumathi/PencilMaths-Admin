'use server';

import { revalidatePath } from 'next/cache';
import { requireStaffOrTeacher } from '@/lib/auth';
import { redirectWith, text } from '@/lib/form';
import { UUID, YEARS } from '@/lib/options';
import { createClient } from '@/lib/supabase/server';

// Skill list (AI plan stage 1 step 2, Help/AI/03-skill-list.md). The database functions check again who may change
// the list (admins, and teachers with an open batch in that subject and year group); these actions only turn their
// answers into a message.

const PATH = '/question-bank/skills';
const SCRIPT = 'supabase/migrations/AI/20261204000001_question_bank_skills.sql';
const listPath = (subject: string, year: number) => `${PATH}?${new URLSearchParams({ subject, year: String(year) })}`;

// Our own database messages ("raise exception", code P0001) are shown as they are; others get a general message.
function problem(error: { code?: string; message: string }, fallback: string) {
  if (error.code === 'PGRST202') return `Not set up yet: run ${SCRIPT} in Supabase first.`;
  if (error.code === 'P0001') {
    return error.message === 'Not allowed' ? 'Only admins and teachers of this subject and year group can change its skill list.' : error.message;
  }
  console.error('skill list:', error.message);
  return fallback;
}

async function start(form: FormData) {
  await requireStaffOrTeacher();
  const subject = text(form, 'subject_id');
  const year = Number(text(form, 'year_group'));
  if (!subject || !YEARS.includes(year)) redirectWith(PATH, 'error', 'Choose a subject and year group.');
  return { subject, year, back: listPath(subject, year), supabase: await createClient() };
}

// One skill per Lesson library lesson name, grouped by module. Running it again only adds lessons that are new.
export async function startSkillList(form: FormData) {
  const { subject, year, back, supabase } = await start(form);
  const { data, error } = await supabase.rpc('start_skill_list', { p_subject: subject, p_year: year });
  if (error) redirectWith(back, 'error', problem(error, 'Could not start the skill list.'));
  revalidatePath(PATH);
  redirectWith(back, 'ok', data
    ? `Added ${data} skills from the Lesson library's lesson names. Add finer skills, or retire ones you don't need.`
    : 'Nothing new to add: every lesson name is already on the list.');
}

// A skill typed by hand. Adding one that was retired brings it back.
export async function addSkill(form: FormData) {
  const { subject, year, back, supabase } = await start(form);
  const name = text(form, 'name');
  if (!name) redirectWith(back, 'error', 'Type the skill\'s name.');
  const { error } = await supabase.rpc('add_skill', {
    p_subject: subject, p_year: year, p_name: name, p_module: text(form, 'module') || null,
  });
  if (error) redirectWith(back, 'error', problem(error, 'Could not add the skill.'));
  revalidatePath(PATH);
  redirectWith(back, 'ok', `Skill added: "${name.replace(/\s+/g, ' ').toLowerCase()}".`);
}

export async function retireSkill(form: FormData) {
  const { back, supabase } = await start(form);
  const id = text(form, 'skill_id');
  if (!UUID.test(id)) redirectWith(back, 'error', 'Skill not found.');
  const { error } = await supabase.rpc('retire_skill', { p_skill: id });
  if (error) redirectWith(back, 'error', problem(error, 'Could not retire the skill.'));
  revalidatePath(PATH);
  redirectWith(back, 'ok', 'Skill retired. Questions already tagged with it keep their tag.');
}
