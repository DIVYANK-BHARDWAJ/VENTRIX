UPDATE public.profiles
SET
    system_role = 'ADMIN',
    team_id = NULL,
    team_role = NULL
WHERE id = (
    SELECT id
    FROM auth.users
    WHERE email = 'divyank.bhardwaj2006@gmail.com'
);