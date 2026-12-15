let cardStorage = new LocalStorage();

@Entry(cardStorage)
@Component
struct RecentFilesCard {
  @LocalStorageProp('title') title: string = 'FileFlow 最近文件';
  @LocalStorageProp('line1') line1: string = '暂无访问记录';
  @LocalStorageProp('line2') line2: string = '';
  @LocalStorageProp('line3') line3: string = '';
  @LocalStorageProp('footer') footer: string = '点按打开 FileFlow';

  build() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Image($r('app.media.entry_icon'))
          .width(28)
          .height(28)
          .borderRadius(8)
        Text('FileFlow')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(Color.White)
          .maxLines(1)
        Blank()
        Text('最近访问')
          .fontSize(10)
          .fontColor('#CCFFFFFF')
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Divider()
        .color('#33FFFFFF')
        .strokeWidth(1)

      Column({ space: 8 }) {
        Row({ space: 7 }) {
          Row()
            .width(6)
            .height(6)
            .borderRadius(3)
            .backgroundColor('#7DD3FC')
          Text(this.line1)
            .fontSize(14)
            .fontColor(Color.White)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        }
        .width('100%')

        if (this.line2.length > 0) {
          Row({ space: 7 }) {
            Row()
              .width(6)
              .height(6)
              .borderRadius(3)
              .backgroundColor('#BAE6FD')
            Text(this.line2)
              .fontSize(14)
              .fontColor('#F0F9FF')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
        }

        if (this.line3.length > 0) {
          Row({ space: 7 }) {
            Row()
              .width(6)
              .height(6)
              .borderRadius(3)
              .backgroundColor('#E0F2FE')
            Text(this.line3)
              .fontSize(14)
              .fontColor('#F0F9FF')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
        }
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Start)

      Text(this.footer)
        .fontSize(10)
        .fontColor('#CCFFFFFF')
        .maxLines(1)
        .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(16)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor('#2563EB')
    .borderRadius(18)
    .onClick(() => {
      postCardAction(this, {
        action: 'router',
        bundleName: 'com.fileflow.smartmanager',
        abilityName: 'EntryAbility',
        params: {}
      });
    })
  }
}
