// Compile la page surprise : node build.mjs [--dev] [sortie]
import esbuild from 'esbuild';
const dev = process.argv.includes('--dev'), out = process.argv.slice(2).find((a) => !a.startsWith('--')) || new URL('../hosting/s.js', import.meta.url).pathname.replace(/^\/([A-Z]:)/i, '$1');
const r = await esbuild.build({
  entryPoints: [new URL('surprise/main.js', import.meta.url).pathname.replace(/^\/([A-Z]:)/i, '$1')], outfile: out, bundle: true, minify: !dev, format: 'iife', target: 'es2020', charset: 'utf8',
  define: { __DEV__: String(dev) }, legalComments: 'linked', banner: { js: '// Généré depuis web/surprise (npm run build) : ne pas modifier ici.' }, metafile: true, logLevel: 'warning',
});
for (const [f, o] of Object.entries(r.metafile.outputs)) console.log(f, Math.round(o.bytes / 1024), 'Ko');
