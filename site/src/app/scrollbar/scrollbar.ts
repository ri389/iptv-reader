import { Component, DestroyRef, ElementRef, afterNextRender, inject, viewChild } from '@angular/core';

const minThumb = 48;

/** Size and place of the thumb, in pixels. Null when the whole page is visible. */
export function thumbFor(view: number, total: number, top: number): { size: number; at: number } | null {
  if (total <= view) return null;
  const size = Math.max(minThumb, (view * view) / total);
  const at = (Math.min(Math.max(top, 0), total - view) / (total - view)) * (view - size);
  return { size, at };
}

/**
 * Floats over the page: a browser's own scrollbar always keeps an opaque
 * strip. Mouse only (see the styles); phones keep theirs. Wheel and keyboard
 * scrolling stay the browser's.
 */
@Component({
  selector: 'app-scrollbar',
  template: '<div #thumb class="thumb"></div>',
  host: {
    class: 'scrollbar',
    'aria-hidden': 'true',
    '(pointerdown)': 'grab($event)',
    '(pointermove)': 'drag($event)',
    '(pointerup)': 'release()',
    '(pointercancel)': 'release()',
  },
})
export class Scrollbar {
  private readonly host = inject<ElementRef<HTMLElement>>(ElementRef).nativeElement;
  private readonly thumb = viewChild.required<ElementRef<HTMLElement>>('thumb');

  /** Where the pointer holds the thumb, from its top edge. */
  private held: number | null = null;

  constructor() {
    const destroy = inject(DestroyRef);
    afterNextRender(() => {
      const place = () => this.place();
      addEventListener('scroll', place, { passive: true });
      addEventListener('resize', place);
      // Pictures and opened questions change the height of the page.
      const watcher = 'ResizeObserver' in window ? new ResizeObserver(place) : null;
      watcher?.observe(document.body);
      destroy.onDestroy(() => {
        removeEventListener('scroll', place);
        removeEventListener('resize', place);
        watcher?.disconnect();
      });
      place();
    });
  }

  private measure() {
    const root = document.documentElement;
    return { view: root.clientHeight, total: root.scrollHeight, top: scrollY };
  }

  private place(): void {
    const { view, total, top } = this.measure();
    const t = thumbFor(view, total, top);
    this.host.hidden = !t;
    if (!t) return;
    const style = this.thumb().nativeElement.style;
    style.height = `${t.size}px`;
    style.transform = `translateY(${t.at}px)`;
  }

  protected grab(event: PointerEvent): void {
    const { view, total, top } = this.measure();
    const t = thumbFor(view, total, top);
    if (!t || event.button !== 0) return;
    event.preventDefault();
    const inside = event.clientY - t.at;
    // Beside the thumb, it comes under the pointer.
    this.held = inside >= 0 && inside <= t.size ? inside : t.size / 2;
    this.host.setPointerCapture(event.pointerId);
    this.host.classList.add('held');
    this.drag(event);
  }

  protected drag(event: PointerEvent): void {
    if (this.held === null) return;
    const { view, total, top } = this.measure();
    const t = thumbFor(view, total, top);
    if (!t) return;
    const ratio = (event.clientY - this.held) / (view - t.size);
    scrollTo({ top: ratio * (total - view), behavior: 'instant' });
  }

  protected release(): void {
    this.held = null;
    this.host.classList.remove('held');
  }
}
