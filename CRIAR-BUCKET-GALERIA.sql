-- ============================================================
-- AGNEP — Criar o bucket "galeria" do Supabase Storage
-- ============================================================
-- Visitantes veem as fotos; só administrador envia, troca ou apaga.
-- As regras de acesso e os limites de tipo e tamanho ficam em
-- supabase/migrations/20261230000000_correcoes_seguranca.sql.
-- Rode este arquivo primeiro e aquele em seguida.
INSERT INTO storage.buckets (id, name, public)
VALUES ('galeria', 'galeria', true)
ON CONFLICT (id) DO NOTHING;
