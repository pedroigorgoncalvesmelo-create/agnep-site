# Como criar o administrador e definir a senha

Senhas ficam só no Supabase. Nunca as escreva em arquivos do projeto.

1. Abra o [painel do Supabase](https://supabase.com/dashboard) e entre no projeto da AGNEP.
2. Em **Authentication → Users**, crie o usuário com **Add user** ou abra o que já existe.
3. Defina uma senha longa e exclusiva, guardada em um gerenciador de senhas.
4. Para dar acesso ao painel `/admin`, rode `CONFIGURACAO-ADMIN.sql` no **SQL Editor**, conferindo antes o e-mail do script.

O site não tem mais tela de cadastro, e nenhum e-mail vira administrador automaticamente. Em **Authentication → Sign In / Providers**, mantenha **Allow new users to sign up** desligado.
