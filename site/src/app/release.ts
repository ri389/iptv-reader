/** The published version. Change these lines for each release. */
export const version = '1.0.0';

const base = `https://github.com/ri389/iptv-reader/releases/download/v${version}`;

export type Platform = 'windows' | 'android';

export const files: Record<Platform, { url: string; size: string }> = {
  windows: { url: `${base}/IPTV-Reader-${version}-Setup.exe`, size: '27 Mo' },
  android: { url: `${base}/IPTV-Reader-${version}.apk`, size: '42 Mo' },
};
