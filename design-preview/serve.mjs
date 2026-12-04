// Local-only static server for the design review gallery. Not used by any production build or server.
// Serves design-preview/ plus the single shared token stylesheet; every other repository path returns 404.
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { dirname, extname, join, normalize, sep } from 'node:path';
import { fileURLToPath } from 'node:url';

const galleryRoot = dirname(fileURLToPath(import.meta.url));
const tokensFile = join(galleryRoot, '..', 'src', 'shared', 'tokens.css');
const port = Number(process.env.GALLERY_PORT ?? 5180);
const types = { '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8', '.png': 'image/png', '.js': 'text/javascript' };

function resolveRequest(url) {
  const pathname = decodeURIComponent(new URL(url, 'http://localhost').pathname);
  if (pathname === '/') return { redirect: '/design-preview/' };
  if (pathname === '/src/shared/tokens.css') return { file: tokensFile };
  if (!pathname.startsWith('/design-preview/')) return null;
  const relative = pathname.slice('/design-preview/'.length) || 'index.html';
  const target = normalize(join(galleryRoot, relative.endsWith('/') ? `${relative}index.html` : relative));
  if (!target.startsWith(galleryRoot + sep) || target.endsWith('serve.mjs')) return null;
  return { file: target };
}

createServer(async (req, res) => {
  const match = resolveRequest(req.url ?? '/');
  if (match?.redirect) {
    res.writeHead(302, { Location: match.redirect }).end();
    return;
  }
  if (!match) {
    res.writeHead(404).end('Not found');
    return;
  }
  try {
    const body = await readFile(match.file);
    res.writeHead(200, { 'Content-Type': types[extname(match.file)] ?? 'application/octet-stream', 'X-Robots-Tag': 'noindex', 'Cache-Control': 'no-store' }).end(body);
  } catch {
    res.writeHead(404).end('Not found');
  }
}).listen(port, () => console.log(`Design gallery: http://localhost:${port}/design-preview/`));
