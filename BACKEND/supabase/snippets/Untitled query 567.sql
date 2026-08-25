set role anon;
select current_user, has_schema_privilege(current_user, 'public', 'usage');
select 1 from trabajadores limit 1;
reset role;