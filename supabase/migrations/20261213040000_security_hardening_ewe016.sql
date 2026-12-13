-- EWE-016: Revoke anon/PUBLIC EXECUTE on RLS SECURITY DEFINER helpers
REVOKE ALL ON FUNCTION public.current_system_role() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.current_system_role() TO authenticated;

REVOKE ALL ON FUNCTION public.current_team_id() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.current_team_id() TO authenticated;
