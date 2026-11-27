import { build } from 'esbuild';
import { cp, readFile, writeFile } from 'node:fs/promises';

// Keep the original CRA source and template usable by the AWS build.
await cp('public', 'build', { recursive: true });
const result = await build({
  entryPoints: ['src/index.js'],
  bundle: true,
  minify: true,
  target: ['es2020'],
  loader: { '.js': 'jsx' },
  outdir: 'build/static',
  entryNames: '[name]-[hash]',
  assetNames: '[name]-[hash]',
  metafile: true,
  define: {
    'process.env.NODE_ENV': JSON.stringify('production'),
    'process.env.REACT_APP_BACKEND_URL': JSON.stringify(process.env.REACT_APP_BACKEND_URL || '/api/tasks'),
  },
  logLevel: 'info',
});
const outputs = Object.entries(result.metafile.outputs);
const entry = outputs.find(([, value]) => value.entryPoint)?.[0];
const css = outputs.find(([path]) => path.endsWith('.css'))?.[0];
if (!entry) throw new Error('No browser entry bundle generated');
let html = (await readFile('public/index.html', 'utf8')).replaceAll('%PUBLIC_URL%', '');
if (css) html = html.replace('</head>', `<link rel="stylesheet" href="/${css.replace(/^build\//, '')}" /></head>`);
html = html.replace('</body>', `<script defer src="/${entry.replace(/^build\//, '')}"></script></body>`);
await writeFile('build/index.html', html);
