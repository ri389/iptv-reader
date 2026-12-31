export type Device = 'windows' | 'android' | 'apple' | 'other';

/** Which of our files suits the visitor, from the browser's own description. */
export function deviceFrom(userAgent: string): Device {
  if (/android/i.test(userAgent)) return 'android';
  if (/iphone|ipad|ipod|macintosh/i.test(userAgent)) return 'apple';
  if (/windows/i.test(userAgent)) return 'windows';
  return 'other';
}
