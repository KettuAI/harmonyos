// The model menu, the desktop's model picker as a card, ported from Kettu for iOS ModelMenu.swift:
// the agent's models with their speed, quality and cost bars, More models, the effort, the
// agent's switches, Switch agent, and a line at the foot about the chosen model. More models and
// Switch agent are levels inside the card; choosing a model or an agent closes it.

import type { ConfigChoice, SessionConfig } from '@kettu/kit';
import {
  effortDial, groupModels, isBooleanOn, isBooleanOption, modelConfigSelects, modelRating, modelVendorMark,
  splitModelName, switchesOf, ultracodeOption,
} from '@kettu/kit';
import type { EffortStop, ModelGroup } from '@kettu/kit';
import type { LiveAgent } from '../state/LiveSessions';
import type { ThemePalette } from '../theme/Palette';
import { scaledFont } from '../theme/Typography';
import { agentMarkMedia } from './AgentMark';
import { KettuIcon } from './KettuIcon';
import { KettuSegmented } from './ComposerParts';

const BAR_WIDTH: number = 32;
const BAR_GAP: number = 10;
const MAIN_ROWS: number = 4;

/** A model's speed, quality and cost as three meters of five segments. */
@Component
struct RatingBars {
  @Prop speed: number = 0;
  @Prop quality: number = 0;
  @Prop cost: number = 0;
  @Prop lit: boolean = false;
  @Prop isDark: boolean = false;
  @Prop control: string = '#0060E2';

  private onColor(): string {
    if (this.lit) return this.control;
    return this.isDark ? '#42FFFFFF' : '#33000000';
  }

  private offColor(): string {
    return this.isDark ? '#17FFFFFF' : '#12000000';
  }

  private litOpacity(): number {
    return this.lit ? 0.78 : 1;
  }

  build() {
    Row({ space: BAR_GAP }) {
      this.BarColumn(this.speed);
      this.BarColumn(this.quality);
      this.BarColumn(this.cost);
    }
    .opacity(this.litOpacity());
  }

  @Builder
  private BarColumn(level: number) {
    Row({ space: 2 }) {
      ForEach([0, 1, 2, 3, 4], (step: number) => {
        Row()
          .width((BAR_WIDTH - 8) / 5)
          .height(4)
          .borderRadius(1)
          .backgroundColor(step < level ? this.onColor() : this.offColor());
      }, (step: number): string => step.toString());
    }
    .width(BAR_WIDTH);
  }
}

/** A model or agent row's vendor mark, falling back to the harness's first letter. */
@Component
struct VendorMark {
  @Prop agentId: string = '';
  @Prop markSize: number = 18;
  @Prop isDark: boolean = false;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (agentMarkMedia(this.agentId, this.isDark) !== null) {
        Image(agentMarkMedia(this.agentId, this.isDark) as Resource)
          .width(this.markSize)
          .height(this.markSize)
          .objectFit(ImageFit.Contain);
      } else {
        Text((this.agentId.split('~')[0] || '?').substring(0, 1).toUpperCase())
          .fontSize(this.markSize * 0.52)
          .fontWeight(FontWeight.Medium)
          .fontColor('#8A8A8E');
      }
    }
    .width(this.markSize)
    .height(this.markSize);
  }
}

/** A level's search field, on the card's wash with a hairline. */
@Component
struct MenuSearchBox {
  @Prop query: string = '';
  @Prop promptText: string = '';
  @Prop palette: ThemePalette;
  onQuery: (text: string) => void = () => {};

  build() {
    Row({ space: 8 }) {
      KettuIcon({ icon: 'search', iconSize: 15, tint: this.palette.faint });
      TextInput({ placeholder: this.promptText, text: this.query })
        .layoutWeight(1)
        .height(36)
        .fontSize(15)
        .fontColor(this.palette.ink)
        .placeholderColor(this.palette.faint)
        .backgroundColor(Color.Transparent)
        .padding(0)
        .onChange((value: string) => this.onQuery(value));
      if (this.query.length > 0) {
        Row() {
          KettuIcon({ icon: 'x-circle', iconSize: 15, tint: this.palette.faint });
        }
        .onClick(() => this.onQuery(''));
      }
    }
    .width('100%')
    .height(36)
    .padding({ left: 10, right: 10 })
    .borderRadius(10)
    .backgroundColor(this.palette.hover)
    .border({ width: 0.5, color: this.palette.line })
    .margin({ left: 6, right: 6, bottom: 4 });
  }
}

type MenuLevel = 'main' | 'more' | 'agents';

@Component
export struct ModelMenuCard {
  @Prop options: SessionConfig[] = [];
  @Prop agents: LiveAgent[] = [];
  @Prop agentId: string = '';
  @Prop hostName: string = '';
  @Prop palette: ThemePalette;
  @Prop textSizeIndex: number = 2;
  @Prop isDark: boolean = false;
  @Prop cardMaxHeight: number = 520;
  @Prop strings: MenuStrings;
  onPick: (id: string, value: string | boolean) => void = () => {};
  onSwitchAgent: (agentId: string) => void = () => {};
  onClose: () => void = () => {};
  @State level: MenuLevel = 'main';
  @State query: string = '';
  @State mainHeight: number = 0;

  private modelOption(): SessionConfig | undefined {
    return this.options.find((option: SessionConfig): boolean => option.category === 'model' && !isBooleanOption(option));
  }

  private effortOption(): SessionConfig | undefined {
    return this.options.find((option: SessionConfig): boolean => option.category === 'thought_level' && !isBooleanOption(option));
  }

  /** The first four models, and the chosen one in the fourth row when it is not among them. */
  private shownModels(): ConfigChoice[] {
    const choices = this.modelOption()?.choices ?? [];
    const first = choices.slice(0, MAIN_ROWS);
    const chosen = choices.find((choice: ConfigChoice): boolean => choice.value === this.modelOption()?.value);
    if (chosen === undefined || first.some((choice: ConfigChoice): boolean => choice.value === chosen.value)) {
      return first;
    }
    return first.slice(0, MAIN_ROWS - 1).concat([chosen]);
  }

  private moreModels(): ConfigChoice[] {
    const shown = this.shownModels().map((choice: ConfigChoice): string => choice.value);
    return (this.modelOption()?.choices ?? []).filter((choice: ConfigChoice): boolean => !shown.includes(choice.value));
  }

  private filteredMore(): ConfigChoice[] {
    const text = this.query.trim().toLowerCase();
    const all = this.moreModels();
    if (text.length === 0) return all;
    return all.filter((choice: ConfigChoice): boolean => choice.name.toLowerCase().includes(text));
  }

  private filteredAgents(): LiveAgent[] {
    const text = this.query.trim().toLowerCase();
    if (text.length === 0) return this.agents;
    return this.agents.filter((agent: LiveAgent): boolean => agent.name.toLowerCase().includes(text));
  }

  /** The height a second level keeps, so the card does not jump. */
  private levelHeight(): number {
    return Math.min(this.cardMaxHeight, Math.max(this.mainHeight, 360));
  }

  private goBack(): void {
    this.query = '';
    this.level = 'main';
  }

  build() {
    Column() {
      if (this.level === 'main') {
        this.MainLevel();
      } else if (this.level === 'more') {
        this.MoreLevel();
      } else {
        this.AgentsLevel();
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(6);
  }

  // MARK: The main level

  @Builder
  private MainLevel() {
    Column() {
      Scroll() {
        Column() {
          if (this.modelOption() !== undefined && this.shownModels().length > 0) {
            this.ModelsHead();
            ForEach(this.shownModels(), (choice: ConfigChoice) => {
              this.ModelRow(choice);
            }, (choice: ConfigChoice): string => choice.value);
            if (this.moreModels().length > 0) {
              this.MoreModelsRow();
            }
          }
          this.SettingsRows();
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .onAreaChange((_old: Area, next: Area): void => {
          this.mainHeight = Number(next.height);
        });
      }
      .scrollBar(BarState.Off)
      .constraintSize({ maxHeight: Math.max(120, this.cardMaxHeight - 30) })
      .width('100%');
      this.FootLine(this.footText());
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  /** What the foot says: the chosen model's line, or its name. */
  private footText(): string {
    const chosen = this.shownModels().find((choice: ConfigChoice): boolean => choice.value === this.modelOption()?.value);
    if (chosen === undefined) return ' ';
    return splitModelName(chosen).line ?? chosen.name;
  }

  @Builder
  private ModelsHead() {
    Row({ space: 12 }) {
      Text(this.strings.model)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.faint)
        .maxLines(1)
        .layoutWeight(1);
      if (this.shownModels().some((choice: ConfigChoice): boolean => modelRating(choice) !== null)) {
        Row({ space: BAR_GAP }) {
          Text(this.strings.speed).fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.faint)
            .width(BAR_WIDTH).maxLines(1).textOverflow({ overflow: TextOverflow.Clip });
          Text(this.strings.quality).fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.faint)
            .width(BAR_WIDTH).maxLines(1).textOverflow({ overflow: TextOverflow.Clip });
          Text(this.strings.cost).fontSize(11).fontWeight(FontWeight.Medium).fontColor(this.palette.faint)
            .width(BAR_WIDTH).maxLines(1).textOverflow({ overflow: TextOverflow.Clip });
        }
      }
    }
    .width('100%')
    .height(26)
    .padding({ left: 12, right: 12, top: 2 })
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private ModelRow(choice: ConfigChoice) {
    Row({ space: 10 }) {
      VendorMark({ agentId: modelVendorMark(choice, this.agentId), markSize: 18, isDark: this.isDark })
        .width(20);
      Column({ space: 1 }) {
        Row({ space: 4 }) {
          Text(splitModelName(choice).name)
            .fontSize(scaledFont(15, this.textSizeIndex))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.palette.ink)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          if (this.modelOption()?.value === choice.value) {
            KettuIcon({ icon: 'check', iconSize: 12, tint: this.palette.control });
          }
        }
        .alignItems(VerticalAlign.Center);
        if (splitModelName(choice).line !== null) {
          Text(splitModelName(choice).line ?? '')
            .fontSize(scaledFont(12.5, this.textSizeIndex))
            .fontColor(this.palette.ink3)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1);
      if (modelRating(choice) !== null) {
        RatingBars({
          speed: modelRating(choice)?.speed ?? 0,
          quality: modelRating(choice)?.quality ?? 0,
          cost: modelRating(choice)?.cost ?? 0,
          lit: this.modelOption()?.value === choice.value,
          isDark: this.isDark,
          control: this.palette.control,
        });
      } else if (this.shownModels().some((row: ConfigChoice): boolean => modelRating(row) !== null)) {
        Text(this.strings.varies)
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontColor(this.palette.faint)
          .width(BAR_WIDTH * 3 + BAR_GAP * 2);
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
    .borderRadius(12)
    .onClick(() => {
      const option = this.modelOption();
      if (option !== undefined) {
        this.onPick(option.id, choice.value);
      }
      this.onClose();
    });
  }

  @Builder
  private MoreModelsRow() {
    Row({ space: 8 }) {
      Text(this.strings.moreModels)
        .fontSize(scaledFont(15, this.textSizeIndex))
        .fontColor(this.palette.ink2)
        .layoutWeight(1);
      Text(this.moreModels().length.toString())
        .fontSize(scaledFont(12.5, this.textSizeIndex))
        .fontColor(this.palette.faint);
      KettuIcon({ icon: 'chevron-right', iconSize: 13, tint: this.palette.faint });
    }
    .width('100%')
    .constraintSize({ minHeight: 40 })
    .padding({ left: 12, right: 12 })
    .borderRadius(12)
    .onClick(() => {
      this.query = '';
      this.level = 'more';
    });
  }

  /** Effort, model-config selects, the agent's switches and Switch agent, under a hairline. */
  @Builder
  private SettingsRows() {
    if (this.effortOption() !== undefined || modelConfigSelects(this.options).length > 0 ||
      switchesOf(this.options).length > 0 || this.agents.length > 1) {
      Column() {
        Row()
          .width('100%')
          .height(0.5)
          .backgroundColor(this.palette.lineSubtle)
          .margin({ left: -6, right: -6, top: 4, bottom: 4 });
        if (this.effortOption() !== undefined && effortDial(this.effortOption() as SessionConfig).stops.length > 0) {
          this.EffortRow();
        }
        ForEach(modelConfigSelects(this.options), (option: SessionConfig) => {
          this.SelectRow(option);
        }, (option: SessionConfig): string => option.id);
        ForEach(switchesOf(this.options), (option: SessionConfig) => {
          this.SwitchRow(option);
        }, (option: SessionConfig): string => option.id);
        if (this.agents.length > 1) {
          this.SwitchAgentRow();
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start);
    }
  }

  @Builder
  private EffortRow() {
    Column({ space: 6 }) {
      Text(this.effortOption()?.name ?? '')
        .fontSize(scaledFont(12.5, this.textSizeIndex))
        .fontColor(this.palette.ink3);
      KettuSegmented({
        options: effortDial(this.effortOption() as SessionConfig).stops.map((stop: EffortStop): string => stop.value),
        names: effortDial(this.effortOption() as SessionConfig).stops.map((stop: EffortStop): string => stop.name),
        selection: effortDial(this.effortOption() as SessionConfig).shown ?? '',
        palette: this.palette,
        onPick: (value: string): void => {
          const option = this.effortOption();
          if (option !== undefined && value !== option.value) this.onPick(option.id, value);
        },
      });
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 12, right: 12, top: 8, bottom: 6 });
  }

  @Builder
  private SelectRow(option: SessionConfig) {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Text(option.name)
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontColor(this.palette.ink3);
        Blank()
          .layoutWeight(1);
        if (option.choices.find((choice: ConfigChoice): boolean => choice.value === option.value)?.description !== undefined) {
          Text(option.choices.find((choice: ConfigChoice): boolean => choice.value === option.value)?.description ?? '')
            .fontSize(11.5)
            .fontColor(this.palette.faint)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
      }
      .width('100%');
      KettuSegmented({
        options: option.choices.map((choice: ConfigChoice): string => choice.value),
        names: option.choices.map((choice: ConfigChoice): string => choice.name),
        selection: typeof option.value === 'string' ? option.value : '',
        palette: this.palette,
        onPick: (value: string): void => {
          if (value !== option.value) this.onPick(option.id, value);
        },
      });
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 12, right: 12, top: 8, bottom: 6 });
  }

  @Builder
  private SwitchRow(option: SessionConfig) {
    Row({ space: 10 }) {
      KettuIcon({
        icon: ultracodeOption([option]) !== undefined ? 'sparkles' :
          option.id.toLowerCase().includes('fast') ? 'bolt' : 'sliders',
        iconSize: 17,
        tint: isBooleanOn(option) ? this.palette.ink : this.palette.iconInk,
      })
        .width(20);
      Text(option.name)
        .fontSize(scaledFont(15, this.textSizeIndex))
        .fontColor(isBooleanOn(option) && ultracodeOption([option]) !== undefined ? this.palette.violet : this.palette.ink)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
      // shortcut: the native switch swallows taps inside the card's layered hit stack without
      // firing, so the row takes the tap and the toggle is display-only, force-rebuilt by the
      // value branch; upgrade if ArkUI fixes nesting.
      if (isBooleanOn(option)) {
        Toggle({ type: ToggleType.Switch, isOn: true })
          .selectedColor(this.palette.switchOn)
          .width(36)
          .height(20)
          .hitTestBehavior(HitTestMode.None);
      } else {
        Toggle({ type: ToggleType.Switch, isOn: false })
          .selectedColor(this.palette.switchOn)
          .width(36)
          .height(20)
          .hitTestBehavior(HitTestMode.None);
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 42 })
    .padding({ left: 12, right: 12 })
    .borderRadius(12)
    .onClick((): void => {
      const now = this.options.find((item: SessionConfig): boolean => item.id === option.id);
      this.onPick(option.id, !(now !== undefined && isBooleanOn(now)));
    });
  }

  @Builder
  private SwitchAgentRow() {
    Row({ space: 10 }) {
      KettuIcon({ icon: 'relay', iconSize: 17, tint: this.palette.iconInk })
        .width(20);
      Text(this.strings.switchAgent)
        .fontSize(scaledFont(15, this.textSizeIndex))
        .fontColor(this.palette.ink)
        .maxLines(1)
        .layoutWeight(1);
      KettuIcon({ icon: 'chevron-right', iconSize: 13, tint: this.palette.faint });
    }
    .width('100%')
    .constraintSize({ minHeight: 42 })
    .padding({ left: 12, right: 12 })
    .borderRadius(12)
    .onClick(() => {
      this.query = '';
      this.level = 'agents';
    });
  }

  // MARK: The More models level

  @Builder
  private MoreLevel() {
    Column() {
      this.BackRow(this.strings.moreModels, this.query.length === 0 ?
        this.moreModels().length.toString() : `${this.filteredMore().length} / ${this.moreModels().length}`);
      MenuSearchBox({ query: this.query, promptText: this.strings.searchModels, palette: this.palette,
        onQuery: (text: string): void => {
          this.query = text;
        } });
      Scroll() {
        Column() {
          if (this.filteredMore().length === 0) {
            Text(this.strings.noModelsMatch)
              .fontSize(scaledFont(14, this.textSizeIndex))
              .fontColor(this.palette.ink3)
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 24, bottom: 24 });
          }
          ForEach(groupModels(this.filteredMore()), (group: ModelGroup) => {
            if (groupModels(this.filteredMore()).length > 1 && group.name.length > 0) {
              Text(group.name)
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.faint)
                .padding({ left: 12, right: 12, top: 10, bottom: 4 })
                .width('100%');
            }
            ForEach(group.items, (choice: ConfigChoice) => {
              this.MoreRow(choice);
            }, (choice: ConfigChoice): string => choice.value);
          }, (group: ModelGroup): string => group.name);
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }
      .scrollBar(BarState.Off)
      .layoutWeight(1)
      .width('100%');
      this.FootLine(this.strings.footFrom.replace('{agent}', this.agents.find((agent: LiveAgent): boolean => agent.id === this.agentId)?.name ?? this.agentId));
    }
    .width('100%')
    .height(this.levelHeight())
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private MoreRow(choice: ConfigChoice) {
    Row({ space: 10 }) {
      VendorMark({ agentId: modelVendorMark(choice, this.agentId), markSize: 18, isDark: this.isDark })
        .width(20);
      Text(choice.name)
        .fontSize(scaledFont(15, this.textSizeIndex))
        .fontWeight(FontWeight.Medium)
        .fontColor(this.palette.ink)
        .layoutWeight(1);
      if (this.modelOption()?.value === choice.value) {
        KettuIcon({ icon: 'check', iconSize: 13, tint: this.palette.control });
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 42 })
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .borderRadius(12)
    .backgroundColor(this.modelOption()?.value === choice.value ? this.palette.selected : Color.Transparent)
    .onClick(() => {
      const option = this.modelOption();
      if (option !== undefined) {
        this.onPick(option.id, choice.value);
      }
      this.onClose();
    });
  }

  // MARK: The agents level

  @Builder
  private AgentsLevel() {
    Column() {
      this.BackRow(this.strings.switchAgent, '');
      if (this.agents.length > 7) {
        MenuSearchBox({ query: this.query, promptText: this.strings.switchAgent, palette: this.palette,
          onQuery: (text: string): void => {
            this.query = text;
          } });
      }
      Scroll() {
        Column() {
          ForEach(this.filteredAgents(), (agent: LiveAgent) => {
            Row({ space: 10 }) {
              VendorMark({ agentId: agent.id, markSize: 20, isDark: this.isDark })
                .width(20);
              Text(agent.name)
                .fontSize(scaledFont(15, this.textSizeIndex))
                .fontWeight(FontWeight.Medium)
                .fontColor(this.palette.ink)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1);
              if (agent.id === this.agentId) {
                KettuIcon({ icon: 'check', iconSize: 13, tint: this.palette.control });
              }
            }
            .width('100%')
            .constraintSize({ minHeight: 44 })
            .padding({ left: 12, right: 12 })
            .borderRadius(12)
            .backgroundColor(agent.id === this.agentId ? this.palette.selected : Color.Transparent)
            .onClick(() => {
              this.onSwitchAgent(agent.id);
            });
          }, (agent: LiveAgent): string => agent.id);
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }
      .scrollBar(BarState.Off)
      .constraintSize({ maxHeight: Math.max(120, this.cardMaxHeight - 96) })
      .width('100%');
      this.FootLine(this.strings.agentsOn.replace('{host}', this.hostName));
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  // MARK: Shared rows

  @Builder
  private BackRow(title: string, count: string) {
    Row({ space: 10 }) {
      KettuIcon({ icon: 'back', iconSize: 16, tint: this.palette.ink3 })
        .width(20);
      Text(title)
        .fontSize(scaledFont(15, this.textSizeIndex))
        .fontWeight(FontWeight.Bold)
        .fontColor(this.palette.ink)
        .maxLines(1)
        .layoutWeight(1);
      if (count.length > 0) {
        Text(count)
          .fontSize(scaledFont(12.5, this.textSizeIndex))
          .fontColor(this.palette.faint);
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 42 })
    .padding({ left: 12, right: 12 })
    .borderRadius(12)
    .onClick(() => this.goBack());
  }

  /** The last row: one quiet line, under a hairline from edge to edge. */
  @Builder
  private FootLine(text: string) {
    Column() {
      Row()
        .width('100%')
        .height(0.5)
        .backgroundColor(this.palette.lineSubtle)
        .margin({ left: -6, right: -6 });
      Text(text)
        .fontSize(scaledFont(12.5, this.textSizeIndex))
        .fontColor(this.palette.ink3)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .padding({ left: 12, right: 12, top: 9, bottom: 4 });
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .margin({ top: 4 });
  }
}

/** The strings the model menu shows; the agent's own names come from the host. */
export interface MenuStrings {
  model: string;
  speed: string;
  quality: string;
  cost: string;
  moreModels: string;
  searchModels: string;
  noModelsMatch: string;
  switchAgent: string;
  agentsOn: string;
  varies: string;
  footFrom: string;
}
