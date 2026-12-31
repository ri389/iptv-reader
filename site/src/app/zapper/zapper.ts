import { Component, ElementRef, computed, inject, signal } from '@angular/core';
import { features } from './features';

/** The channel list on one side, the app on the screen next to it. */
@Component({
  selector: 'app-zapper',
  templateUrl: './zapper.html',
})
export class Zapper {
  private readonly host = inject<ElementRef<HTMLElement>>(ElementRef);

  protected readonly features = features;
  protected readonly index = signal(0);
  protected readonly current = computed(() => features[this.index()]);

  /** Empty until the first zap: no channel number over the first picture. */
  protected readonly zaps = signal<number[]>([]);

  protected zap(to: number, focus = false): void {
    const next = (to + features.length) % features.length;
    if (next !== this.index()) {
      this.index.set(next);
      this.zaps.update(([last = 0]) => [last + 1]);
    }
    if (focus) this.host.nativeElement.querySelectorAll<HTMLElement>('[role=tab]')[next].focus();
  }

  protected onKey(event: KeyboardEvent): void {
    const digit = Number(event.key);
    const to =
      event.key === 'ArrowDown' || event.key === 'ArrowRight' ? this.index() + 1
      : event.key === 'ArrowUp' || event.key === 'ArrowLeft' ? this.index() - 1
      : event.key === 'Home' ? 0
      : event.key === 'End' ? features.length - 1
      : digit >= 1 && digit <= features.length ? digit - 1
      : null;
    if (to === null) return;
    event.preventDefault();
    this.zap(to, true);
  }
}
