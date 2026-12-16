// Reassemble the original unmodified regression suite from two readable source files.
// Run: node mock-tests.js BasketCloseGuard.mq5
const fs = require('node:fs');
const path = require('node:path');
const source = ['mock-tests.part1.txt', 'mock-tests.part2.txt']
  .map(file => fs.readFileSync(path.join(__dirname, file), 'utf8')).join('');
// The suite uses CommonJS globals, so provide the same context as the original file.
const run = new Function('require', 'module', 'exports', '__filename', '__dirname', source);
run(require, module, exports, __filename, __dirname);
