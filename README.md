# App AD3 CIADSETA · Congregação Nova Jerusalém

Site instalável (PWA) feito em Flutter, com banco no Supabase.

**Endereço oficial:** https://nova-jerusalem.pages.dev (Cloudflare Pages, publica sozinho a partir do ramo `site`).
Cópia secundária: https://samuel-slv.github.io/app-nova-jerusalem/ (GitHub Pages).

## Telas
- Horário dos Cultos
- Agenda do Campo (calendário colorido por tipo: Culto Geral, Santa Ceia, Senhoras, Senhores, Jovens, Quartenal, Crianças…)
- Pedidos de Oração (público no mural ou privado; urgente; atendimento pela liderança)
- Bíblia (Bíblia Livre, Textus Receptus, licença CC BY 3.0 BR; texto em `assets/biblia`)
- Ofertar (PIX com QR Code e Copia e Cola)
- Ministérios
- Fale Conosco
- Área da Liderança (cadeado no topo): administrador principal entra com e-mail; os outros, com nome de usuário (senha inicial trocada no primeiro login)
- Política de Privacidade, Termos de Uso e Exclusão de dados (`/#/privacidade`, `/#/termos`, `/#/exclusao-de-dados`)

## Onde mexer
| Arquivo | O que é |
|---|---|
| `lib/config.dart` | chaves do Supabase e nomes |
| `lib/theme.dart` | cores |
| `assets/` | logo, ícone e foto de fundo (`fundo.jpg`) |
| `supabase/banco.sql` | banco de dados (rodar no SQL Editor do Supabase) |
| `.github/workflows/publicar.yml` | gera o APK e publica o site sozinho |

O passo a passo completo está no guia que veio junto.
