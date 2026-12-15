import { CategoryUsage } from '../core/CoreTypes';
import { categoryColor } from '../common/UiConstants';

/**
 * A compact segmented bar showing category proportions. Empty categories are
 * omitted so the remaining colored segments always sum to 100%.
 */
@Component
export struct CategoryBar {
  @Prop data: CategoryUsage[] = [];
  barHeight: number = 12;

  private nonZeroUsages(): CategoryUsage[] {
    const result: CategoryUsage[] = [];
    for (let i = 0; i < this.data.length; i++) {
      if (this.data[i].bytes > 0) {
        result.push(this.data[i]);
      }
    }
    return result;
  }

  build() {
    Row() {
      ForEach(this.nonZeroUsages(), (usage: CategoryUsage) => {
        Row()
          .height(this.barHeight)
          .width((usage.ratio * 100).toFixed(2) + '%')
          .backgroundColor(categoryColor(usage.category))
      }, (usage: CategoryUsage) => usage.category)
    }
    .width('100%')
    .height(this.barHeight)
    .borderRadius(this.barHeight / 2)
    .clip(true)
    .backgroundColor('#EDF3FB')
  }
}
