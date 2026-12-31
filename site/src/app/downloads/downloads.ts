import { Component } from '@angular/core';
import { android32, files, version } from '../release';

@Component({
  selector: 'app-downloads',
  templateUrl: './downloads.html',
})
export class Downloads {
  protected readonly android32 = android32;
  protected readonly files = files;
  protected readonly version = version;
}
