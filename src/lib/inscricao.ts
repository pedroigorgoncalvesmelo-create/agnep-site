import { supabase } from "@/integrations/supabase/client";

/*
  Inscreve um e-mail nos avisos pela função `inscrever_email` do banco, que
  valida o endereço, limita o volume e responde igual para e-mail novo ou já
  inscrito (não revela quem está na lista).
  Retorna null em caso de sucesso ou a mensagem de erro para exibir.
*/
export async function inscreverEmail(email: string): Promise<string | null> {
  const { error } = await supabase.rpc("inscrever_email", { p_email: email });
  if (!error) return null;
  if (error.code === "22023") return "Por favor, digite um e-mail válido.";
  if (error.code === "54000") return "Muitas inscrições no momento. Tente de novo mais tarde.";
  console.error("[inscricao] erro:", error);
  return "Não foi possível concluir a inscrição agora. Tente de novo mais tarde.";
}
