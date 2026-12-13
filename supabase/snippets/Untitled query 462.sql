SELECT
    u.email,
    p.system_role,
    p.team_id,
    p.team_role
FROM auth.users u
JOIN public.profiles p
    ON p.id = u.id
WHERE u.email = 'divyank.bhardwaj2006@gmail.com';