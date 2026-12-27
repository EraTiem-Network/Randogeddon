// Writes the themes' stylesheets, themes.css and fonts.css, into static/shared/ (beside their fonts), where app.html
// links them: in the page's head, so its first paint has the theme's colours (a stylesheet a script loads later would
// flash the browser's white first). Runs before `dev` and `build` (npm's `pre` scripts); they are not in Git.
import { writeFileSync } from 'node:fs';
import { fontsCss, themesCss } from '../src/lib/shared/css.ts';

const folder = new URL('../static/shared/', import.meta.url);
writeFileSync(new URL('themes.css', folder), themesCss());
writeFileSync(new URL('fonts.css', folder), fontsCss());
console.log('wrote static/shared/themes.css and fonts.css');
