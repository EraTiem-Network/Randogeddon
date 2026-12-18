// Copies the theme stylesheets and fonts the Gradle task `:shared-js:assembleWeb` makes from `shared` (themes.css,
// fonts.css, fonts/) into static/shared/, where app.html links them: in the page's head, so its first paint has the
// theme's colours (a stylesheet a script loads later would flash the browser's white first). Runs before `dev` and
// `build` (npm's `pre` scripts); static/shared/ is not in Git.
import { cpSync, existsSync, rmSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const web = join(dirname(fileURLToPath(import.meta.url)), '..');
const from = join(web, '..', 'shared-js', 'build', 'web');
const to = join(web, 'static', 'shared');

const wanted = ['themes.css', 'fonts.css', 'fonts'];
const missing = wanted.filter((name) => !existsSync(join(from, name)));
if (missing.length > 0) {
  console.error(`${from} has no ${missing.join(', ')}: run ./gradlew :shared-js:assembleWeb first`);
  process.exit(1);
}
rmSync(to, { recursive: true, force: true });
for (const name of wanted) cpSync(join(from, name), join(to, name), { recursive: true });
console.log(`copied ${wanted.join(', ')} from ${from}`);
