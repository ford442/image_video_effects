/**
 * console.error messages a test file causes on purpose. setupTests.ts fails a test on any other
 * console.error; call this at the top of the file (or in a describe block's beforeEach).
 */
export const allowedConsoleErrors: RegExp[] = [];

export function allowConsoleErrors(...patterns: RegExp[]): void {
  allowedConsoleErrors.push(...patterns);
}
