-- AGNEP — Conferência de segurança (somente leitura)
-- Rode no SQL Editor depois da migração 20261230000000. O esperado é NENHUMA linha.
SELECT 'Tabela sem RLS' AS problema, c.relname AS onde, NULL AS regra
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public' AND c.relkind IN ('r','p') AND NOT c.relrowsecurity
UNION ALL
SELECT 'Escrita sem exigir administrador', schemaname || '.' || tablename, policyname
FROM pg_policies
WHERE (schemaname = 'public' OR (schemaname = 'storage' AND tablename = 'objects'))
  AND cmd <> 'SELECT'
  AND concat_ws(' ', qual, with_check) !~ '(has_role|user_roles)'
UNION ALL
SELECT 'Administrador automático por e-mail', tgrelid::regclass::text, tgname
FROM pg_trigger WHERE tgname = 'on_auth_user_created_grant_admin'
UNION ALL
SELECT 'Bucket sem limite de tipo ou tamanho', id, NULL
FROM storage.buckets WHERE file_size_limit IS NULL OR allowed_mime_types IS NULL;
