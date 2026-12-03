-- Run once in a new Supabase project.
begin;
create table public.tasks(id uuid primary key default gen_random_uuid(), ticket_number bigint generated always as identity unique, demand text not null check(char_length(trim(demand)) between 1 and 100), status text not null default 'pending' check(status in ('pending','processing','completed','cancelled')), priority integer not null default 0, feedback text check(char_length(feedback)<=200), created_at timestamptz not null default now(), started_at timestamptz, completed_at timestamptz);
create unique index single_processing on public.tasks(status) where status='processing';
create table public.task_owners(task_id uuid primary key references public.tasks(id), user_id uuid not null references auth.users(id));
create index owner_lookup on public.task_owners(user_id);
create table public.admins(user_id uuid primary key references auth.users(id));
create table public.system_settings(id integer primary key check(id=1), accepting_tasks boolean not null default true, announcement text not null default '');
insert into public.system_settings(id) values(1);
create table public.task_events(id bigint generated always as identity primary key, task_id uuid references public.tasks(id), actor_id uuid, action text not null, created_at timestamptz default now());
alter table public.tasks enable row level security;
alter table public.task_owners enable row level security;
alter table public.admins enable row level security;
alter table public.system_settings enable row level security;
alter table public.task_events enable row level security;
revoke all on public.tasks,public.task_owners,public.admins,public.system_settings,public.task_events from anon,authenticated;
grant select on public.tasks,public.system_settings to anon,authenticated;
grant select on public.task_owners,public.admins to authenticated;
create policy read_tasks on public.tasks for select to anon,authenticated using(true);
create policy read_settings on public.system_settings for select to anon,authenticated using(true);
create policy own_tasks on public.task_owners for select to authenticated using(user_id=auth.uid());
create policy own_admin on public.admins for select to authenticated using(user_id=auth.uid());
create function public.create_task(p_demand text) returns public.tasks language plpgsql security definer set search_path='' as $$
declare t public.tasks; u uuid:=auth.uid();
begin
 if u is null then raise exception '请先登录'; end if;
 perform pg_advisory_xact_lock(72001);
 if not (select accepting_tasks from public.system_settings where id=1) then raise exception '已暂停取号'; end if;
 if p_demand is null or char_length(trim(p_demand)) not between 1 and 100 then raise exception '请输入1至100字'; end if;
 if (select count(*) from public.tasks t join public.task_owners o on o.task_id=t.id where o.user_id=u and t.status in ('pending','processing'))>=3 then raise exception '最多三个未完成任务'; end if;
 if exists(select 1 from public.tasks t join public.task_owners o on o.task_id=t.id where o.user_id=u and t.created_at>now()-interval '10 seconds') then raise exception '提交过快，请稍后再试'; end if;
 insert into public.tasks(demand) values(trim(p_demand)) returning * into t;
 insert into public.task_owners values(t.id,u);
 insert into public.task_events(task_id,actor_id,action) values(t.id,u,'create');
 return t;
end $$;
create function public.change_task(p_id uuid,p_action text,p_feedback text default null,p_priority integer default 0) returns void language plpgsql security definer set search_path='' as $$
declare s text; u uuid:=auth.uid(); a boolean;
begin
 if u is null then raise exception '未登录'; end if;
 perform pg_advisory_xact_lock(72001);
 select exists(select 1 from public.admins where user_id=u) into a;
 select status into s from public.tasks where id=p_id for update;
 if s is null then raise exception '任务不存在'; end if;
 if not a and not (p_action='cancel' and s='pending' and exists(select 1 from public.task_owners where task_id=p_id and user_id=u)) then raise exception '无权限'; end if;
 if p_action='start' and s='pending' then update public.tasks set status='processing',started_at=now() where id=p_id;
 elsif p_action='complete' and s='processing' then update public.tasks set status='completed',feedback=p_feedback,completed_at=now() where id=p_id;
 elsif p_action='return' and s='processing' then update public.tasks set status='pending',started_at=null where id=p_id;
 elsif p_action='cancel' and s in ('pending','processing') then update public.tasks set status='cancelled' where id=p_id;
 elsif p_action='priority' and s='pending' then update public.tasks set priority=p_priority where id=p_id;
 else raise exception '非法状态转换'; end if;
 insert into public.task_events(task_id,actor_id,action) values(p_id,u,p_action);
end $$;
create function public.set_settings(p_accepting boolean,p_announcement text) returns void language plpgsql security definer set search_path='' as $$ begin
 if not exists(select 1 from public.admins where user_id=auth.uid()) then raise exception '无权限'; end if;
 perform pg_advisory_xact_lock(72001);
 update public.system_settings set accepting_tasks=p_accepting,announcement=left(coalesce(p_announcement,''),300) where id=1;
end $$;
revoke all on function public.create_task(text),public.change_task(uuid,text,text,integer),public.set_settings(boolean,text) from public,anon;
grant execute on function public.create_task(text),public.change_task(uuid,text,text,integer),public.set_settings(boolean,text) to authenticated;
alter publication supabase_realtime add table public.tasks,public.system_settings;
commit;
