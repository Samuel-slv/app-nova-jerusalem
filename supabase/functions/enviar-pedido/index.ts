// Edge Function "enviar-pedido" (Supabase, Deno)
// Recebe um pedido de oração + token do Cloudflare Turnstile, confere o token no servidor da
// Cloudflare e só então grava o pedido chamando public.inserir_pedido_verificado (service role).
// As MESMAS regras do banco valem aqui (tamanhos, telefone, limites, mensagem única): quem decide é
// o gatilho limitar_pedidos. Esta função só acrescenta a verificação do CAPTCHA.
//
// Segredos (Supabase > Edge Functions > Secrets):
//   TURNSTILE_SECRET            chave secreta do widget Turnstile (Cloudflare)
//   SUPABASE_URL                (já existe por padrão)
//   SUPABASE_SERVICE_ROLE_KEY   (já existe por padrão; NUNCA vai para o app)
// Publicar: supabase functions deploy enviar-pedido
// Ativar a exigência: update public.seguranca_config set exigir_captcha_pedidos = true where id = 1;

const ORIGEM_PERMITIDA = "https://nova-jerusalem.pages.dev";
const HOST_ESPERADO = "nova-jerusalem.pages.dev";
const MSG_GENERICA = "Não foi possível enviar agora. Tente de novo em alguns minutos.";

function cors(_origem: string | null): Record<string, string> {
  // Só o site oficial pode chamar pelo navegador (qualquer outra origem é recusada pelo navegador)
  return {
    "Access-Control-Allow-Origin": ORIGEM_PERMITIDA,
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Max-Age": "86400",
    "Vary": "Origin",
  };
}

function resposta(status: number, corpo: unknown, origem: string | null): Response {
  return new Response(JSON.stringify(corpo), {
    status,
    headers: { ...cors(origem), "Content-Type": "application/json; charset=utf-8" },
  });
}

function texto(v: unknown, max: number): string | null {
  if (v === null || v === undefined) return null;
  if (typeof v !== "string") throw new Error("campo inválido");
  if (v.length > max) throw new Error("Texto muito longo.");
  return v;
}

function booleano(v: unknown, padrao: boolean): boolean {
  if (v === null || v === undefined) return padrao;
  if (typeof v !== "boolean") throw new Error("campo inválido");
  return v;
}

function ipDaRequisicao(req: Request): string {
  const cf = req.headers.get("cf-connecting-ip")?.trim();
  if (cf) return cf.slice(0, 64);
  const xff = req.headers.get("x-forwarded-for")?.split(",")[0]?.trim();
  return (xff ?? "").slice(0, 64);
}

Deno.serve(async (req: Request) => {
  const origem = req.headers.get("origin");
  if (req.method === "OPTIONS") {
    return new Response(null, { status: origem === ORIGEM_PERMITIDA ? 204 : 403, headers: cors(origem) });
  }
  if (req.method !== "POST") return resposta(405, { erro: MSG_GENERICA }, origem);
  // CORS restrito: navegador de outro site não usa esta função
  if (origem !== ORIGEM_PERMITIDA) return resposta(403, { erro: MSG_GENERICA }, origem);

  const segredo = Deno.env.get("TURNSTILE_SECRET");
  const url = Deno.env.get("SUPABASE_URL");
  const chave = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!segredo || !url || !chave) return resposta(503, { erro: MSG_GENERICA }, origem);

  // Corpo pequeno: o pedido tem no máximo ~2,5 mil caracteres
  const bruto = await req.text();
  if (bruto.length > 16_000) return resposta(413, { erro: "Texto muito longo." }, origem);

  let dados: Record<string, unknown>;
  let params: Record<string, unknown>;
  let token: string;
  try {
    dados = JSON.parse(bruto);
    if (typeof dados !== "object" || dados === null || Array.isArray(dados)) throw new Error("corpo inválido");
    token = texto(dados.token, 2048) ?? "";
    params = {
      p_nome: texto(dados.nome, 200),
      p_telefone: texto(dados.telefone, 40),
      p_motivo: texto(dados.motivo, 60),
      p_por_quem: texto(dados.por_quem, 300),
      p_pedido: texto(dados.pedido, 2000),
      p_publico: booleano(dados.publico, false),
      p_urgente: booleano(dados.urgente, false),
      p_anonimo: booleano(dados.anonimo, false),
      p_quer_contato: booleano(dados.quer_contato, true),
      p_consentiu: booleano(dados.consentiu, false),
      p_ip: ipDaRequisicao(req),
    };
  } catch (e) {
    const msg = e instanceof Error && e.message === "Texto muito longo." ? e.message : "Dados inválidos.";
    return resposta(400, { erro: msg }, origem);
  }
  if (!token) return resposta(400, { erro: "Confirme a verificação de segurança." }, origem);

  // 1) Turnstile: confere o token no servidor da Cloudflare
  try {
    const form = new FormData();
    form.append("secret", segredo);
    form.append("response", token);
    if (params.p_ip) form.append("remoteip", String(params.p_ip));
    const r = await fetch("https://challenges.cloudflare.com/turnstile/v0/siteverify", {
      method: "POST",
      body: form,
    });
    const v = await r.json() as { success?: boolean; hostname?: string };
    if (!v.success || (v.hostname && v.hostname !== HOST_ESPERADO)) {
      return resposta(400, { erro: "A verificação de segurança falhou. Atualize a página e tente de novo." }, origem);
    }
  } catch (_) {
    return resposta(502, { erro: MSG_GENERICA }, origem);
  }

  // 2) Grava pelo banco (as regras e limites são do gatilho limitar_pedidos)
  try {
    const r = await fetch(`${url}/rest/v1/rpc/inserir_pedido_verificado`, {
      method: "POST",
      headers: {
        "apikey": chave,
        "Authorization": `Bearer ${chave}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify(params),
    });
    const corpo = await r.json().catch(() => null) as unknown;
    if (!r.ok) {
      // Mensagens do banco já são amigáveis (ex.: limite, telefone inválido); repassa só o texto.
      const m = (corpo && typeof corpo === "object" && "message" in corpo)
        ? String((corpo as { message: unknown }).message).slice(0, 200)
        : MSG_GENERICA;
      return resposta(r.status >= 500 ? 502 : 400, { erro: m }, origem);
    }
    return resposta(200, { codigo: typeof corpo === "string" ? corpo : null }, origem);
  } catch (_) {
    return resposta(502, { erro: MSG_GENERICA }, origem);
  }
});
