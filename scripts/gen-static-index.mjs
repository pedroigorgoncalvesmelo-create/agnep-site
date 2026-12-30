/*
  gen-static-index.mjs
  ------------------------------------------------------------
  O QUE faz:
  - Usa o handler de produção do TanStack Start (dist/server/server.js)
    para renderizar a página inicial (rota "/") uma única vez.
  - Extrai o HTML completo gerado (splash de carregamento + app shell).
  - Escreve o arquivo dist/client/index.html estático.

  POR QUE é necessário:
  - O TanStack Start com ssr:false NÃO gera index.html estático no build:
    todo o HTML é produzido em tempo de execução pelo handler Node.
  - A Vercel (plano Hobby, sem functions Node customizadas para este caso)
    serve apenas arquivos estáticos do outputDirectory (dist/client).
    Sem index.html, todas as rotas retornavam 404.
  - Gerando um index.html estático com o shell da aplicação, o site passa a
    funcionar como SPA: o reescrita (rewrite) do vercel.json entrega esse
    index.html para qualquer rota, e o React hidrata/rota no cliente.

  QUANDO rodar:
  - Após o "vite build" (o dist/server precisa existir).
  - Na Vercel: buildCommand = "vite build && node scripts/gen-static-index.mjs"
*/
import { createHash } from "node:crypto";
import { mkdirSync, writeFileSync, existsSync } from "node:fs";
import { dirname, resolve } from "node:path";

const repoRoot = resolve(import.meta.dirname, "..");
const distClient = resolve(repoRoot, "dist/client");

// Carrega o handler de produção gerado pelo build
const server = await import(resolve(distClient, "../server/server.js"));

// Renderiza a rota raiz para obter o HTML completo da aplicação
const response = await server.default.fetch(
  new Request("http://localhost/"),
  {},
  {}
);
let html = await response.text();

if (!html.includes("DOCTYPE")) {
  throw new Error(
    `O HTML gerado não contém DOCTYPE (status ${response.status}). Ajuste a rota raiz.`
  );
}

/*
  Content-Security-Policy: só rodam os scripts do próprio site e os scripts
  embutidos deste HTML, identificados pelo hash. Por isso ela é gerada aqui, a
  cada build, e não no vercel.json. X-Frame-Options continua no vercel.json,
  porque a CSP em <meta> não controla frames.
*/
const hashes = [...html.matchAll(/<script(?![^>]*\ssrc=)[^>]*>([\s\S]*?)<\/script>/g)].map(
  ([, code]) => `'sha256-${createHash("sha256").update(code).digest("base64")}'`
);
const csp = [
  "default-src 'self'",
  `script-src 'self' ${[...new Set(hashes)].join(" ")}`,
  "style-src 'self' 'unsafe-inline' https://fonts.googleapis.com",
  "font-src 'self' data: https://fonts.gstatic.com",
  "img-src 'self' data: blob: https:",
  "connect-src 'self' https://*.supabase.co wss://*.supabase.co",
  "frame-src https://www.youtube.com https://www.google.com",
  "object-src 'none'",
  "base-uri 'self'",
  "form-action 'self'",
].join("; ");
// Logo após o charset, que precisa estar no início do documento, e antes de qualquer script.
const anchor = html.match(/<meta charset=[^>]*>/i)?.[0];
if (!anchor || html.indexOf("<script") < html.indexOf(anchor)) {
  throw new Error("Não encontrei onde inserir a CSP no HTML gerado.");
}
html = html.replace(anchor, `${anchor}<meta http-equiv="Content-Security-Policy" content="${csp}"/>`);

// Garante o diretório de saída
mkdirSync(distClient, { recursive: true });

// Escreve o index.html estático (fallback da SPA)
writeFileSync(resolve(distClient, "index.html"), html);
console.log(`✔ index.html estático gerado em ${resolve(distClient, "index.html")} (${html.length} bytes)`);
