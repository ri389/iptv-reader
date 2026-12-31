import { Component, afterNextRender, computed, signal } from '@angular/core';
import { Device, deviceFrom } from './device';
import { Downloads } from './downloads/downloads';
import { Questions } from './questions/questions';
import { Platform, files } from './release';
import { Scrollbar } from './scrollbar/scrollbar';
import { Zapper } from './zapper/zapper';

@Component({
  selector: 'app-root',
  imports: [Downloads, Questions, Scrollbar, Zapper],
  templateUrl: './app.html',
})
export class App {
  /** The page is rendered ahead of time, so the device is only known in the browser. */
  protected readonly device = signal<Device>('other');

  /** The visitor's own system comes first. */
  protected readonly choices = computed(() => {
    const order: Platform[] = this.device() === 'android' ? ['android', 'windows'] : ['windows', 'android'];
    return order.map((id) => ({ id, name: id === 'windows' ? 'Windows' : 'Android', ...files[id] }));
  });

  constructor() {
    afterNextRender(() => this.device.set(deviceFrom(navigator.userAgent)));
  }
}
