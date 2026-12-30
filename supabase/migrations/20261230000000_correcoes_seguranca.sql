-- ============================================================
-- AGNEP — Correções de segurança (30/12/2026)
-- ============================================================
-- Execute UMA vez no SQL Editor do Supabase. Rodar de novo não causa problema.
-- Não apaga conteúdo do site, contas nem administradores existentes.
-- Tudo roda em uma transação: se algo falhar, nada é alterado.
--
-- Publique a versão nova do site logo em seguida: a versão antiga usa um
-- INSERT direto na tabela `inscricoes`, que deixa de ser permitido aqui.

BEGIN;

-- ------------------------------------------------------------
-- 1. Administrador deixa de ser concedido automaticamente por e-mail
-- ------------------------------------------------------------
DROP TRIGGER IF EXISTS on_auth_user_created_grant_admin ON auth.users;
DROP FUNCTION IF EXISTS public.handle_initial_admin();

-- Ninguém altera papéis pela API; só pelo painel do Supabase.
REVOKE ALL ON public.user_roles FROM anon, authenticated;
GRANT SELECT ON public.user_roles TO authenticated;

-- ------------------------------------------------------------
-- 2. Arquivos: só administrador envia, troca ou apaga
-- ------------------------------------------------------------
-- Remove toda regra de escrita que cite os buckets do site, inclusive as
-- criadas por scripts avulsos, e recria as regras corretas.
DO $$
DECLARE p record;
BEGIN
  FOR p IN
    SELECT policyname FROM pg_policies
    WHERE schemaname = 'storage' AND tablename = 'objects' AND cmd <> 'SELECT'
      AND concat_ws(' ', qual, with_check) ~ '''(documentos|galeria|patrocinadores|equipe)'''
  LOOP
    EXECUTE format('DROP POLICY %I ON storage.objects', p.policyname);
  END LOOP;
END $$;

CREATE POLICY "Admin insert storage agnep" ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id IN ('documentos','galeria','patrocinadores','equipe') AND public.has_role(auth.uid(), 'admin'));
CREATE POLICY "Admin update storage agnep" ON storage.objects FOR UPDATE TO authenticated
  USING (bucket_id IN ('documentos','galeria','patrocinadores','equipe') AND public.has_role(auth.uid(), 'admin'))
  WITH CHECK (bucket_id IN ('documentos','galeria','patrocinadores','equipe') AND public.has_role(auth.uid(), 'admin'));
CREATE POLICY "Admin delete storage agnep" ON storage.objects FOR DELETE TO authenticated
  USING (bucket_id IN ('documentos','galeria','patrocinadores','equipe') AND public.has_role(auth.uid(), 'admin'));

-- Tipo e tamanho passam a ser conferidos pelo servidor (iguais aos de src/lib/storage.ts).
UPDATE storage.buckets SET file_size_limit = 10485760,
  allowed_mime_types = ARRAY['application/pdf'] WHERE id = 'documentos';
UPDATE storage.buckets SET file_size_limit = 5242880,
  allowed_mime_types = ARRAY['image/jpeg','image/jpg','image/png','image/webp','image/gif'] WHERE id = 'galeria';
UPDATE storage.buckets SET file_size_limit = 2097152,
  allowed_mime_types = ARRAY['image/png','image/svg+xml','image/webp'] WHERE id = 'patrocinadores';
UPDATE storage.buckets SET file_size_limit = 5242880,
  allowed_mime_types = ARRAY['image/jpeg','image/jpg','image/png','image/webp'] WHERE id = 'equipe';

-- ------------------------------------------------------------
-- 3. Biblioteca de imagens: leitura pública, escrita só de administrador
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.biblioteca (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  imagem_url text NOT NULL,
  legenda text,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.biblioteca ENABLE ROW LEVEL SECURITY;

DO $$
DECLARE p record;
BEGIN
  FOR p IN SELECT policyname FROM pg_policies WHERE schemaname = 'public' AND tablename = 'biblioteca'
  LOOP
    EXECUTE format('DROP POLICY %I ON public.biblioteca', p.policyname);
  END LOOP;
END $$;

REVOKE ALL ON public.biblioteca FROM anon, authenticated;
GRANT SELECT ON public.biblioteca TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.biblioteca TO authenticated;
CREATE POLICY "biblioteca leitura publica" ON public.biblioteca FOR SELECT USING (true);
CREATE POLICY "biblioteca escrita por admin" ON public.biblioteca FOR ALL TO authenticated
  USING (public.has_role(auth.uid(), 'admin'))
  WITH CHECK (public.has_role(auth.uid(), 'admin'));

-- ------------------------------------------------------------
-- 4. Auditoria do painel volta a gravar
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.admin_audit_log (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id),
  action text NOT NULL,
  table_name text NOT NULL,
  record_id text,
  details jsonb,
  ip_address text,
  user_agent text,
  created_at timestamptz NOT NULL DEFAULT now()
);
-- `site_content` usa chave de texto, por isso record_id não pode ser uuid.
ALTER TABLE public.admin_audit_log ALTER COLUMN record_id TYPE text USING record_id::text;
ALTER TABLE public.admin_audit_log ENABLE ROW LEVEL SECURITY;

-- O registro é gravado só pelo gatilho; nem administrador edita ou forja pela API.
REVOKE ALL ON public.admin_audit_log FROM anon, authenticated;
GRANT SELECT ON public.admin_audit_log TO authenticated;
DROP POLICY IF EXISTS "Admins can insert audit log" ON public.admin_audit_log;
DROP POLICY IF EXISTS "Admins can view audit log" ON public.admin_audit_log;
CREATE POLICY "Admins can view audit log" ON public.admin_audit_log FOR SELECT TO authenticated
  USING (public.has_role(auth.uid(), 'admin'));

CREATE OR REPLACE FUNCTION public.log_admin_action()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_old jsonb := CASE WHEN TG_OP <> 'INSERT' THEN to_jsonb(OLD) END;
  v_new jsonb := CASE WHEN TG_OP <> 'DELETE' THEN to_jsonb(NEW) END;
  v_row jsonb := COALESCE(v_new, v_old);
BEGIN
  IF public.has_role(auth.uid(), 'admin') THEN
    BEGIN
      INSERT INTO public.admin_audit_log (user_id, action, table_name, record_id, details)
      VALUES (auth.uid(), TG_OP, TG_TABLE_NAME, COALESCE(v_row->>'id', v_row->>'key'),
              jsonb_build_object('old', v_old, 'new', v_new));
    EXCEPTION WHEN OTHERS THEN
      -- Não impede o salvamento, mas deixa o erro visível em Logs > Postgres.
      RAISE WARNING 'auditoria falhou em %: %', TG_TABLE_NAME, SQLERRM;
    END;
  END IF;
  RETURN NULL; -- gatilho AFTER: o retorno é ignorado
END;
$$;
REVOKE EXECUTE ON FUNCTION public.log_admin_action() FROM PUBLIC, anon, authenticated;

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['eventos','resultados','fotos','albuns','videos','documentos','patrocinadores',
                           'equipe','site_content','site_stats','content_blocks','novidades','biblioteca']
  LOOP
    IF to_regclass('public.' || t) IS NOT NULL THEN
      EXECUTE format('DROP TRIGGER IF EXISTS %I ON public.%I', 'audit_' || t, t);
      EXECUTE format('CREATE TRIGGER %I AFTER INSERT OR UPDATE OR DELETE ON public.%I
                      FOR EACH ROW EXECUTE FUNCTION public.log_admin_action()', 'audit_' || t, t);
    END IF;
  END LOOP;
END $$;

-- ------------------------------------------------------------
-- 5. Inscrição de e-mails: validada, limitada e sem revelar quem já está na lista
-- ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.inscricoes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email text NOT NULL UNIQUE,
  ativo boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.inscricoes ENABLE ROW LEVEL SECURITY;

DO $$
DECLARE p record;
BEGIN
  FOR p IN SELECT policyname FROM pg_policies WHERE schemaname = 'public' AND tablename = 'inscricoes'
  LOOP
    EXECUTE format('DROP POLICY %I ON public.inscricoes', p.policyname);
  END LOOP;
END $$;

REVOKE ALL ON public.inscricoes FROM anon, authenticated;
GRANT SELECT, UPDATE, DELETE ON public.inscricoes TO authenticated;
CREATE POLICY "inscricoes_admin" ON public.inscricoes FOR ALL TO authenticated
  USING (public.has_role(auth.uid(), 'admin'))
  WITH CHECK (public.has_role(auth.uid(), 'admin'));

CREATE OR REPLACE FUNCTION public.inscrever_email(p_email text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE v_email text := lower(btrim(p_email));
BEGIN
  IF v_email IS NULL OR length(v_email) > 254
     OR v_email !~ '^[a-z0-9._%+-]+@[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}$' THEN
    RAISE EXCEPTION 'E-mail inválido' USING ERRCODE = '22023';
  END IF;
  -- Fila única: impede burlar o limite com pedidos simultâneos.
  PERFORM pg_advisory_xact_lock(hashtext('agnep_inscrever_email'));
  -- Teto geral do site: 60 novas inscrições por hora.
  IF (SELECT count(*) FROM public.inscricoes WHERE created_at > now() - interval '1 hour') >= 60 THEN
    RAISE EXCEPTION 'Muitas inscrições no momento' USING ERRCODE = '54000';
  END IF;
  -- E-mail repetido recebe a mesma resposta de um novo.
  INSERT INTO public.inscricoes (email) VALUES (v_email) ON CONFLICT (email) DO NOTHING;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.inscrever_email(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.inscrever_email(text) TO anon, authenticated;

-- ------------------------------------------------------------
-- 6. Números da página inicial voltam a ser lidos por visitantes
-- ------------------------------------------------------------
GRANT SELECT ON public.site_stats TO anon;

COMMIT;

-- ============================================================
-- Conferência 1: administradores atuais. Remova quem você não reconhecer.
-- ============================================================
SELECT u.email, u.created_at, u.last_sign_in_at
FROM public.user_roles r JOIN auth.users u ON u.id = r.user_id
WHERE r.role = 'admin';
