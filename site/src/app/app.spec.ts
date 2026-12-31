import { TestBed } from '@angular/core/testing';
import { App } from './app';
import { deviceFrom } from './device';
import { features } from './zapper/features';

async function page(): Promise<HTMLElement> {
  const fixture = TestBed.createComponent(App);
  await fixture.whenStable();
  return fixture.nativeElement;
}

describe('deviceFrom', () => {
  const cases = [
    ['Mozilla/5.0 (Windows NT 10.0; Win64; x64)', 'windows'],
    ['Mozilla/5.0 (Linux; Android 14; Phone)', 'android'],
    ['Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)', 'apple'],
    ['Mozilla/5.0 (X11; Linux x86_64)', 'other'],
  ] as const;
  for (const [ua, device] of cases) it(`${device}`, () => expect(deviceFrom(ua)).toBe(device));
});

describe('page', () => {
  it('links to both files', async () => {
    const links = [...(await page()).querySelectorAll<HTMLAnchorElement>('.downloads a.button')].map((a) => a.href);
    expect(links.length).toBe(2);
    expect(links[0]).toMatch(/Setup\.exe$/);
    expect(links[1]).toMatch(/\.apk$/);
  });

  it('changes channel by click, keyboard and remote, and wraps around', async () => {
    const fixture = TestBed.createComponent(App);
    await fixture.whenStable();
    const el: HTMLElement = fixture.nativeElement;
    const shown = () => el.querySelector('.screen img')!.getAttribute('src');
    const is = async (i: number) => {
      await fixture.whenStable();
      expect(shown()).toBe(`img/${features[i].id}-1600.webp`);
      expect(el.querySelectorAll('[role=tab]')[i].getAttribute('aria-selected')).toBe('true');
    };
    const list = el.querySelector('[role=tablist]')!;
    await is(0);
    el.querySelectorAll<HTMLElement>('[role=tab]')[2].click();
    await is(2);
    list.dispatchEvent(new KeyboardEvent('keydown', { key: 'ArrowDown' }));
    await is(3);
    list.dispatchEvent(new KeyboardEvent('keydown', { key: '1' }));
    await is(0);
    el.querySelector<HTMLElement>('.remote button')!.click();
    await is(features.length - 1);
  });
});
