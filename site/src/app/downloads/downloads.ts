import { Component } from '@angular/core';
import { files, version } from '../release';

@Component({
  selector: 'app-downloads',
  templateUrl: './downloads.html',
})
export class Downloads {
  protected readonly files = files;
  protected readonly version = version;
}
