import { RecentItem, RecentStore, Suggestion, sceneOf } from '../model/RecentStore';
import {
  ACCENT,
  BACKGROUND,
  CONTROL,
  FOREGROUND,
  SECONDARY,
  SURFACE,
  WARNING,
  formatTime
} from './Theme';
import { FileIcon } from './FileIcon';

/**
 * 场景化建议面板。场景由当前小时决定，内容全部来自本机最近打开记录，
 * 没有任何联网或定位依赖，离线环境下同样可用。
 */
@Component
export struct SuggestPanel {
  @Prop @Watch('reload') revision: number = 0;
  @State private suggestions: Suggestion[] = [];
  @State private recents: RecentItem[] = [];
  @State private sceneLabel: string = '';
  @State private clock: string = '';
  store: RecentStore | undefined = undefined;
  onOpen: (path: string) => void = () => {
  };

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    const store = this.store;
    if (!store) {
      return;
    }
    const now = new Date();
    const scene = sceneOf(now.getHours());
    this.sceneLabel = scene.label;
    this.clock = now.getHours().toString().padStart(2, '0') + ':' + now.getMinutes().toString().padStart(2, '0');
    this.suggestions = store.suggest(now.getHours());
    this.recents = store.list();
  }

  @Builder
  private suggestionCard(item: Suggestion) {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Text(item.title)
          .fontSize(11)
          .fontColor(BACKGROUND)
          .backgroundColor(ACCENT)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
          .borderRadius(6)
        Text(item.detail).fontSize(12).fontColor(SECONDARY).layoutWeight(1).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }.width('100%')

      Row({ space: 10 }) {
        Row() {
          FileIcon({ iconKey: item.category, iconSize: 18, tint: ACCENT })
        }.width(40).height(36).justifyContent(FlexAlign.Center)
          .backgroundColor(CONTROL).borderRadius(7)

        Text(item.name).fontSize(15).fontColor(FOREGROUND).layoutWeight(1).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }.width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(13)
    .backgroundColor(SURFACE)
    .borderRadius(10)
    .onClick(() => this.onOpen(item.path))
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Column({ space: 3 }) {
          Text('场景建议').fontSize(18).fontWeight(FontWeight.Medium).fontColor(FOREGROUND)
          Text(this.sceneLabel + ' · ' + this.clock).fontSize(12).fontColor(SECONDARY)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }.width('100%')

      if (this.suggestions.length === 0) {
        Column({ space: 8 }) {
          Text('还没有足够的使用记录').fontSize(16).fontColor(FOREGROUND)
          Text('打开几个文件之后，这里会按时段给出建议。')
            .fontSize(13).fontColor(SECONDARY).textAlign(TextAlign.Center)
        }
        .justifyContent(FlexAlign.Center)
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(SURFACE)
        .borderRadius(10)
      } else {
        Scroll() {
          Column({ space: 12 }) {
            ForEach(this.suggestions, (item: Suggestion) => {
              this.suggestionCard(item)
            }, (item: Suggestion) => item.title + item.path)

            if (this.recents.length > 0) {
              Column({ space: 8 }) {
                Text('最近打开').fontSize(14).fontWeight(FontWeight.Medium).fontColor(FOREGROUND)
                ForEach(this.recents.slice(0, 8), (item: RecentItem) => {
                  Row({ space: 10 }) {
                    Row() {
                      FileIcon({ iconKey: item.category, iconSize: 16, tint: ACCENT })
                    }.width(34).height(30).justifyContent(FlexAlign.Center)
                      .backgroundColor(CONTROL).borderRadius(6)

                    Column({ space: 3 }) {
                      Text(item.name).fontSize(14).fontColor(FOREGROUND).maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
                      Text(formatTime(item.openedAt) + ' · 打开 ' + item.count.toString() + ' 次')
                        .fontSize(11).fontColor(SECONDARY).width('100%')
                    }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                  }
                  .width('100%')
                  .padding({ top: 6, bottom: 6 })
                  .onClick(() => this.onOpen(item.path))
                }, (item: RecentItem) => item.path)
              }
              .alignItems(HorizontalAlign.Start)
              .width('100%')
              .padding(13)
              .backgroundColor(SURFACE)
              .borderRadius(10)
            }
          }.width('100%')
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Auto)
        .align(Alignment.Top)
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .height('100%')
  }
}
