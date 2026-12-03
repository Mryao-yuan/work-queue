-- Run only after the new frontend has been deployed and tested.
DROP FUNCTION IF EXISTS public.create_task(text);
NOTIFY pgrst, 'reload schema';
