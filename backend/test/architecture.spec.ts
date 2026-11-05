import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative, sep } from 'node:path';

// Garde-fou du monolithe modulaire : un module ne peut importer un autre
// module que par son index.ts (son API publique). C'est ce qui permettra
// de sortir un module en microservice sans tout réécrire.
const modulesDir = join(import.meta.dirname, '..', 'src', 'modules');

function listTsFiles(dir: string): string[] {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) return listTsFiles(path);
    return path.endsWith('.ts') ? [path] : [];
  });
}

describe('module boundaries', () => {
  it('only imports other modules through their index.ts', () => {
    const violations: string[] = [];
    for (const file of listTsFiles(modulesDir)) {
      const owner = relative(modulesDir, file).split(sep).at(0);
      const source = readFileSync(file, 'utf8');
      for (const match of source.matchAll(/from\s+'(\.\.\/[^']+)'/g)) {
        const target = match[1];
        const parts = target.split('/');
        // '../<module>/<file>' sort du module courant vers un autre module.
        if (
          parts.at(0) === '..' &&
          parts.length >= 3 &&
          parts.at(1) !== owner &&
          parts.at(1) !== '..'
        ) {
          if (parts.at(2) !== 'index.js' || parts.length > 3) {
            violations.push(`${relative(modulesDir, file)} → ${target}`);
          }
        }
      }
    }
    expect(violations).toEqual([]);
  });
});
