BEGIN;
ALTER TABLE public.tasks ADD COLUMN IF NOT EXISTS requester_name text NOT NULL DEFAULT '匿名用户';
ALTER TABLE public.tasks DROP CONSTRAINT IF EXISTS requester_name_length;
ALTER TABLE public.tasks ADD CONSTRAINT requester_name_length CHECK(char_length(trim(requester_name)) BETWEEN 1 AND 20);
CREATE OR REPLACE FUNCTION public.create_task(p_demand text, p_requester_name text)
RETURNS public.tasks LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 v_task public.tasks;
 v_user_id uuid := auth.uid();
BEGIN
 IF v_user_id IS NULL THEN RAISE EXCEPTION '请先登录'; END IF;
 PERFORM pg_advisory_xact_lock(72001);
 IF NOT (SELECT accepting_tasks FROM public.system_settings WHERE id=1) THEN RAISE EXCEPTION '已暂停取号'; END IF;
 IF p_requester_name IS NULL OR char_length(trim(p_requester_name)) NOT BETWEEN 1 AND 20 THEN RAISE EXCEPTION '请输入1至20字的姓名'; END IF;
 IF p_demand IS NULL OR char_length(trim(p_demand)) NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION '请输入1至100字'; END IF;
 IF (SELECT count(*) FROM public.tasks tk JOIN public.task_owners ow ON ow.task_id=tk.id WHERE ow.user_id=v_user_id AND tk.status IN ('pending','processing'))>=3 THEN RAISE EXCEPTION '最多三个未完成任务'; END IF;
 IF EXISTS(SELECT 1 FROM public.tasks tk JOIN public.task_owners ow ON ow.task_id=tk.id WHERE ow.user_id=v_user_id AND tk.created_at>now()-interval '10 seconds') THEN RAISE EXCEPTION '提交过快，请稍后再试'; END IF;
 INSERT INTO public.tasks(demand,requester_name) VALUES(trim(p_demand),trim(p_requester_name)) RETURNING * INTO v_task;
 INSERT INTO public.task_owners(task_id,user_id) VALUES(v_task.id,v_user_id);
 INSERT INTO public.task_events(task_id,actor_id,action) VALUES(v_task.id,v_user_id,'create');
 RETURN v_task;
END;
$$;
REVOKE ALL ON FUNCTION public.create_task(text,text) FROM public,anon;
GRANT EXECUTE ON FUNCTION public.create_task(text,text) TO authenticated;
COMMIT;
NOTIFY pgrst, 'reload schema';
