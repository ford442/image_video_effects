import '@testing-library/jest-dom/vitest';
import { format } from 'node:util';
import { afterEach, beforeEach } from 'vitest';
import { allowedConsoleErrors } from './test-utils/consoleErrors';

// Keeps a green run readable: log/info/debug/warn from the code under test are dropped, and a
// console.error that no test expects fails that test. A test that expects one spies on
// console.error or declares it with allowConsoleErrors(). `TEST_LOGS=1 npm run test:ci` prints everything.
const showLogs = Boolean(process.env.TEST_LOGS);

/** Errors that are noise rather than failures. */
const IGNORED_ERRORS: RegExp[] = [
  /not wrapped in act\(/,
  /current testing environment is not configured to support act/,
];

const originalError = console.error;
let unexpected: string[] = [];

const recordError = (...args: unknown[]): void => {
  if (showLogs) originalError(...args);
  const message = format(...args);
  const expected = [...IGNORED_ERRORS, ...allowedConsoleErrors];
  if (!expected.some((pattern) => pattern.test(message))) unexpected.push(message);
};

function install(): void {
  console.error = recordError;
  if (showLogs) return;
  console.log = console.info = console.debug = console.warn = () => {};
}

install();

beforeEach(() => {
  unexpected = [];
  install();
});

afterEach(() => {
  const errors = unexpected;
  unexpected = [];
  if (errors.length > 0) {
    throw new Error(`Unexpected console.error (${errors.length}):\n${errors.slice(0, 3).join('\n')}`);
  }
});
