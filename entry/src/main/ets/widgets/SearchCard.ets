import {
  ACCENT,
  BACKGROUND,
  BORDER,
  CONTROL,
  FOREGROUND,
  SECONDARY,
  SURFACE,
  WARNING,
  iconOf
} from '../view/Theme';

/**
 * 桌面卡片。全部内容由 SearchFormAbility 推送，卡片本身不读文件、不发网络请求，
 * 点击通过 postCardAction 路由回应用，搜索和打开文件都在应用内完成。
 *
 * 这里刻意用 postCardAction 而不是 FormLink：实测在 OpenHarmony 7.0 的桌面上，
 * FormLink 的点击会被 FormComponent 接管并打印「formLinkInfos_ empty.」，链接信息没有登记上，
 * 点击等于没反应；postCardAction 走的是卡片事件通道，不依赖那份登记表。
 */

interface CardRouteParams {
  tab: string;
  openPath?: string;
  // 卡片参数过桌面时布尔值会丢成空串（实测 focusSearch 收到的是空字符串），所以用字符串传开关。
  focusSearch?: string;
}

interface CardMessageParams {
  message: string;
}

interface CardAction {
  action: string;
  abilityName?: string;
  params?: CardRouteParams | CardMessageParams;
}

@Entry
@Component
struct SearchCard {
  @LocalStorageProp('scene') scene: string = '';
  @LocalStorageProp('clock') clock: string = '';
  @LocalStorageProp('total') total: string = '';
  @LocalStorageProp('count') count: string = '';
  @LocalStorageProp('reclaim') reclaim: string = '';
  @LocalStorageProp('suggestionTitle') suggestionTitle: string = '';
  @LocalStorageProp('suggestionName') suggestionName: string = '';
  @LocalStorageProp('suggestionPath') suggestionPath: string = '';
  @LocalStorageProp('recentNames') recentNames: string[] = [];
  @LocalStorageProp('recentCategories') recentCategories: string[] = [];
  @LocalStorageProp('recentPaths') recentPaths: string[] = [];

  private route(params: CardRouteParams): void {
    const action: CardAction = {
      action: 'router',
      abilityName: 'EntryAbility',
      params: params
    };
    postCardAction(this, action);
  }

  private send(message: string): void {
    const params: CardMessageParams = { message: message };
    const action: CardAction = { action: 'message', params: params };
    postCardAction(this, action);
  }

  build() {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        Text('文件匣').fontSize(15).fontWeight(FontWeight.Bold).fontColor(FOREGROUND)
        Blank()
        Text(this.scene).fontSize(10).fontColor(BACKGROUND).backgroundColor(ACCENT)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 }).borderRadius(5)
      }.width('100%')

      Row({ space: 6 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(13).fontColor([SECONDARY])
        Text('搜索全部文件').fontSize(12).fontColor(SECONDARY).layoutWeight(1)
      }
      .width('100%')
      .height(32)
      .padding({ left: 10, right: 10 })
      .backgroundColor(CONTROL)
      .borderRadius(8)
      .onClick(() => {
        const params: CardRouteParams = { tab: 'files', focusSearch: 'true' };
        this.route(params);
      })

      if (this.suggestionName.length > 0) {
        Row({ space: 6 }) {
          Text(this.suggestionTitle).fontSize(10).fontColor(WARNING)
          Text(this.suggestionName).fontSize(12).fontColor(FOREGROUND).layoutWeight(1).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .padding({ left: 8, right: 8, top: 5, bottom: 5 })
        .backgroundColor(CONTROL)
        .borderRadius(8)
        .onClick(() => {
          const params: CardRouteParams = { tab: 'suggest', openPath: this.suggestionPath };
          this.route(params);
        })
      }

      Column({ space: 4 }) {
        ForEach(this.recentNames, (name: string, index: number) => {
          Row({ space: 6 }) {
            SymbolGlyph(iconOf(this.recentCategories[index] ?? '其他', false))
              .fontSize(12).fontColor([ACCENT])
            Text(name).fontSize(12).fontColor(FOREGROUND).layoutWeight(1).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .height(22)
          .onClick(() => {
            const params: CardRouteParams = { tab: 'files', openPath: this.recentPaths[index] };
            this.route(params);
          })
        }, (name: string, index: number) => index.toString() + name)
      }
      .width('100%')
      .layoutWeight(1)

      Divider().color(BORDER).strokeWidth(1)

      Row({ space: 6 }) {
        Column({ space: 1 }) {
          Text(this.total).fontSize(13).fontWeight(FontWeight.Medium).fontColor(FOREGROUND)
          Text(this.count).fontSize(10).fontColor(SECONDARY)
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)

        Column({ space: 1 }) {
          Text(this.reclaim).fontSize(10).fontColor(WARNING)
          Text(this.clock).fontSize(10).fontColor(SECONDARY)
        }.alignItems(HorizontalAlign.End)

        SymbolGlyph($r('sys.symbol.arrow_clockwise')).fontSize(13).fontColor([SECONDARY])
          .onClick(() => {
            this.send('refresh');
          })
      }.width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(12)
    .backgroundColor(SURFACE)
    .borderRadius(14)
  }
}
