/*
  Endereço e chave PÚBLICA do Supabase (papel "anon").
  Os dois já vão para o navegador de qualquer visitante; quem protege os dados
  são as regras de acesso (RLS) do banco. Ficam aqui para o site compilar no
  Vercel sem depender de um arquivo .env no GitHub. Variáveis de ambiente, se
  existirem, têm prioridade.

  NUNCA coloque aqui a chave service_role nem a senha de app do Gmail.
*/
export const SUPABASE_PUBLIC_URL: string =
  import.meta.env.VITE_SUPABASE_URL || "https://hngrbuucehrzvpiwqrmp.supabase.co";
export const SUPABASE_PUBLIC_KEY: string =
  import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY ||
  "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImhuZ3JidXVjZWhyenZwaXdxcm1wIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODY0OTM3NDIsImV4cCI6MjEwMjA2OTc0Mn0.W4K8sqChIQy_X8YNPPwr1swpI5NlrsR1P5zOilbvseY";
