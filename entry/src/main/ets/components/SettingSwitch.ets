// The one switch of the app. A flip shows at once and is saved by its owner; when that fails, or a dialog asks
// first, it goes back to what is really on. Moving with the data never counts as a flip.

import { SwitchHold } from '../state/SwitchHold';
import { SoftSwitch } from './SoftSwitch';
import { showAppToast } from './ToastOverlay';

/** What saving a flip gives back: nothing when it is done or asked about elsewhere, `false` when it failed. */
export type SwitchSaving = void | Promise<Object | undefined | void>;

/** Long enough for the switch to be drawn as flipped, so that drawing it back moves it. */
const ASIDE_MS: number = 120;
/** How long the data may take to follow a save that went through. */
const FOLLOW_MS: number = 1200;

@Component
export struct SettingSwitch {
  /** What is really on, read from the state itself: what a `@Builder` was given stays as it was. */
  @Prop @Watch('follow') on: boolean = false;
  @Prop usable: boolean = true;
  @Prop onColor: string = '';
  @Prop track: string = '';
  @Prop small: boolean = false;
  @Prop label: string = '';
  /** Saves a flip. A rejected promise is shown to the person here. */
  onSet: (next: boolean) => SwitchSaving = (): void => {};
  @State private shown: boolean = false;
  private hold: SwitchHold = new SwitchHold();

  aboutToAppear(): void {
    this.shown = this.on;
  }

  follow(): void {
    this.hold.follow(this.on);
    this.shown = this.hold.shows(this.on);
  }

  private flip(next: boolean): void {
    const round = this.hold.flip(next, this.on);
    if (round === 0) return;
    this.shown = next;
    const saving = this.onSet(next);
    if (!(saving instanceof Promise)) {
      this.letGo(round, ASIDE_MS);
      return;
    }
    saving.then((saved: Object | undefined | void): void => {
      this.letGo(round, saved === false ? ASIDE_MS : FOLLOW_MS);
    }).catch((error: Error): void => {
      showAppToast(error.message, '', undefined, 'alert');
      this.letGo(round, ASIDE_MS);
    });
  }

  private letGo(round: number, delay: number): void {
    setTimeout((): void => {
      this.hold.over(round);
      this.shown = this.hold.shows(this.on);
    }, delay);
  }

  build() {
    Toggle({ type: ToggleType.Switch, isOn: this.shown })
      .contentModifier(new SoftSwitch(this.onColor, this.track, this.small))
      .enabled(this.usable)
      .accessibilityText(this.label)
      .onChange((next: boolean): void => this.flip(next));
  }
}
