/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLEditorInternal.h"

// Renaming, stacking, arranging and the page: where items are and what they
// are called.

// The methods the class declares are implemented here.
#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"

@implementation RDLEditor (RDLArrange)

#pragma mark - Renaming an item

- (BOOL)renameItem:(RDLItem *)item to:(NSString *)name {
  RDLReport *report = self.document.report;
  NSString *old = item.name;
  if (item == nil || report == nil)
    return NO;
  if ([name isEqualToString:old])
    return YES;
  if (![RDLReport isValidName:name] || [report itemName:name isTakenBesides:item])
    return NO;
  [self beginGroup:@"Rename"];
  [self setValue:name forKeyPath:@"name" ofItem:item];
  if ([old length])
    for (RDLReferenceSite *site in [report referenceSites]) {
      id renamed = [site valueRenamingReportItem:old to:name];
      if (renamed)
        [self replaceValueAtSite:site with:renamed];
    }
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeStructure]];
  return YES;
}

// Undone by putting back exactly what was there, rather than by renaming back:
// a reference to the new name that was already in the report before the rename
// is not the rename's to change.
- (void)replaceValueAtSite:(RDLReferenceSite *)site with:(id)value {
  [[self undoProxy] replaceValueAtSite:site with:[site value]];
  [site setValue:value];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeStructure]];
}

#pragma mark - Stacking

// Where `item` would land among `siblings` if its ZIndex were `z`.
static NSUInteger RDLPaintPositionWith(NSArray<RDLItem *> *siblings, RDLItem *item, NSInteger z) {
  NSUInteger below = 0, listed = [siblings indexOfObjectIdenticalTo:item];
  for (NSUInteger i = 0; i < [siblings count]; i++) {
    RDLItem *other = siblings[i];
    if (other != item && (other.zIndex < z || (other.zIndex == z && i < listed)))
      below += 1;
  }
  return below;
}

static NSUInteger RDLStackingTarget(NSUInteger at, NSUInteger count, RDLStackingMove move) {
  switch (move) {
  case RDLStackingMoveToFront:
    return count - 1;
  case RDLStackingMoveForward:
    return MIN(at + 1, count - 1);
  case RDLStackingMoveBackward:
    return at ? at - 1 : 0;
  case RDLStackingMoveToBack:
  case RDLStackingMoveUnspecified:
    return 0;
  }
  return at;
}

- (BOOL)canMoveItem:(RDLItem *)item inStacking:(RDLStackingMove)move {
  NSArray<RDLItem *> *siblings = [self.document.report itemListContainingItem:item];
  if ([siblings count] < 2 || move == RDLStackingMoveUnspecified)
    return NO;
  NSUInteger at = [RDLItemsInPaintOrder(siblings) indexOfObjectIdenticalTo:item];
  return at != NSNotFound && RDLStackingTarget(at, [siblings count], move) != at;
}

- (BOOL)moveItem:(RDLItem *)item inStacking:(RDLStackingMove)move {
  if (![self canMoveItem:item inStacking:move])
    return NO;
  NSArray<RDLItem *> *siblings = [[self.document.report itemListContainingItem:item] copy];
  NSArray<RDLItem *> *order = RDLItemsInPaintOrder(siblings);
  NSUInteger at = [order indexOfObjectIdenticalTo:item];
  NSUInteger to = RDLStackingTarget(at, [order count], move);
  // One ZIndex, where one will do: just above the item it passes, or just
  // below it.
  RDLItem *passed = order[to];
  NSInteger z = to > at ? passed.zIndex + 1 : passed.zIndex - 1;
  if (move == RDLStackingMoveToFront)
    z = MAX(item.zIndex, [[order lastObject] zIndex] + 1);
  NSString *action = move == RDLStackingMoveToFront  ? @"Bring to Front"
                     : move == RDLStackingMoveForward ? @"Bring Forward"
                     : move == RDLStackingMoveBackward ? @"Send Backward"
                                                       : @"Send to Back";
  [self beginGroup:action];
  if (z >= 0 && RDLPaintPositionWith(siblings, item, z) == to) {
    [self setValue:@(z) forKeyPath:@"zIndex" ofItem:item];
  } else {
    // No room: the siblings numbered afresh in the order they are to have.
    NSMutableArray<RDLItem *> *wanted = [order mutableCopy];
    [wanted removeObjectAtIndex:at];
    [wanted insertObject:item atIndex:to];
    for (NSUInteger i = 0; i < [wanted count]; i++)
      if (wanted[i].zIndex != (NSInteger)i)
        [self setValue:@(i) forKeyPath:@"zIndex" ofItem:wanted[i]];
  }
  [self endGroup];
  return YES;
}

#pragma mark - Geometry

#pragma mark - Arranging several items

// Where an item sits along the edge in question, and what moving it there
// means: aligning sets one coordinate, so each edge is a pair of small
// functions over the item's box.
static CGFloat RDLEdgeOf(RDLItem *item, RDLAlignEdge edge) {
  switch (edge) {
  case RDLAlignEdgeLeft:
    return item.left;
  case RDLAlignEdgeHorizontalCenter:
    return item.left + item.width / 2;
  case RDLAlignEdgeRight:
    return item.left + item.width;
  case RDLAlignEdgeTop:
    return item.top;
  case RDLAlignEdgeVerticalCenter:
    return item.top + item.height / 2;
  case RDLAlignEdgeBottom:
    return item.top + item.height;
  case RDLAlignEdgeUnspecified:
    break;
  }
  return 0;
}

static BOOL RDLEdgeIsVertical(RDLAlignEdge edge) {
  return edge == RDLAlignEdgeTop || edge == RDLAlignEdgeVerticalCenter || edge == RDLAlignEdgeBottom;
}

- (BOOL)canArrangeItems:(NSArray<RDLItem *> *)items {
  RDLReport *report = self.document.report;
  for (RDLItem *item in items)
    if ([report cellContainingItem:item tablix:NULL] != nil)
      return NO;
  return [items count] > 0;
}

- (BOOL)alignItems:(NSArray<RDLItem *> *)items toEdge:(RDLAlignEdge)edge {
  if ([items count] < 2 || edge == RDLAlignEdgeUnspecified || ![self canArrangeItems:items])
    return NO;
  RDLItem *anchor = [items firstObject];
  CGFloat to = RDLEdgeOf(anchor, edge);
  BOOL vertical = RDLEdgeIsVertical(edge);
  [self beginGroup:@"Align"];
  BOOL any = NO;
  for (RDLItem *item in items) {
    if (item == anchor)
      continue;
    CGFloat delta = to - RDLEdgeOf(item, edge);
    if (delta == 0)
      continue;
    [self moveItem:item
            toLeft:vertical ? item.left : item.left + delta
               top:vertical ? item.top + delta : item.top];
    any = YES;
  }
  [self endGroup];
  return any;
}

- (BOOL)sizeItems:(NSArray<RDLItem *> *)items like:(RDLSizeMatch)match {
  if ([items count] < 2 || match == RDLSizeMatchUnspecified || ![self canArrangeItems:items])
    return NO;
  RDLItem *anchor = [items firstObject];
  [self beginGroup:@"Make Same Size"];
  BOOL any = NO;
  for (RDLItem *item in items) {
    if (item == anchor)
      continue;
    CGFloat width = match == RDLSizeMatchHeight ? item.width : anchor.width;
    CGFloat height = match == RDLSizeMatchWidth ? item.height : anchor.height;
    if (width == item.width && height == item.height)
      continue;
    [self resizeItem:item toWidth:width height:height];
    any = YES;
  }
  [self endGroup];
  return any;
}

// The gaps between them made equal: the two furthest apart stay where they
// are, and the rest are spread between them in the order they lie, not the
// order they were selected in.
- (BOOL)distributeItems:(NSArray<RDLItem *> *)items along:(RDLDistributeAxis)axis {
  if ([items count] < 3 || axis == RDLDistributeAxisUnspecified || ![self canArrangeItems:items])
    return NO;
  BOOL horizontal = axis == RDLDistributeAxisHorizontal;
  NSArray<RDLItem *> *inOrder = [items sortedArrayUsingComparator:^NSComparisonResult(RDLItem *a, RDLItem *b) {
    CGFloat x = horizontal ? a.left : a.top, y = horizontal ? b.left : b.top;
    return x < y ? NSOrderedAscending : (x > y ? NSOrderedDescending : NSOrderedSame);
  }];
  RDLItem *first = [inOrder firstObject], *last = [inOrder lastObject];
  // The room left over once the items themselves are taken out of the span,
  // shared equally between them.
  CGFloat span = horizontal ? (last.left + last.width) - first.left : (last.top + last.height) - first.top;
  CGFloat used = 0;
  for (RDLItem *item in inOrder)
    used += horizontal ? item.width : item.height;
  CGFloat gap = ([inOrder count] - 1) > 0 ? (span - used) / ([inOrder count] - 1) : 0;
  [self beginGroup:@"Distribute"];
  BOOL any = NO;
  CGFloat at = horizontal ? first.left + first.width + gap : first.top + first.height + gap;
  for (NSUInteger i = 1; i + 1 < [inOrder count]; i++) {
    RDLItem *item = inOrder[i];
    CGFloat was = horizontal ? item.left : item.top;
    [self moveItem:item toLeft:horizontal ? at : item.left top:horizontal ? item.top : at];
    any = any || (horizontal ? item.left : item.top) != was;
    at += (horizontal ? item.width : item.height) + gap;
  }
  [self endGroup];
  return any;
}

- (void)moveItem:(RDLItem *)item toLeft:(CGFloat)left top:(CGFloat)top {
  if (item == nil)
    return;
  CGFloat newLeft = [RDLEditor snap:MAX(0, left)];
  CGFloat newTop = [RDLEditor snap:MAX(0, top)];
  if (newLeft == item.left && newTop == item.top)
    return;
  [self beginGroup:@"Move"];
  // One token for the pair, so undo restores both coordinates together.
  if ([self shouldRegisterInverseFor:item token:@"origin"])
    [[self undoProxy] moveItem:item toLeft:item.left top:item.top];
  item.left = newLeft;
  item.top = newTop;
  [self endGroup];
  [self noteChange:[RDLChange itemChange:item keys:@[ @"left", @"top" ] bandKey:nil]];
}

- (void)resizeItem:(RDLItem *)item toWidth:(CGFloat)width height:(CGFloat)height {
  if (item == nil)
    return;
  // A box has a least size, because a box of no size is one nobody can grab.
  // A line is not a box: it runs across or down, and the axis it does not run
  // along is nothing at all -- clamping that to a hundredth of an inch is what
  // made every line in this designer a shallow diagonal.
  BOOL isLine = [item isKindOfClass:[RDLLine class]];
  CGFloat newW = [RDLEditor snap:MAX(isLine ? 0 : 0.1, width)];
  CGFloat newH = [RDLEditor snap:MAX(isLine ? 0 : 0.02, height)];
  // A data region is as wide as its columns and as tall as its rows: setting
  // its own width would leave the grid inside it the size it was and the two
  // drawn on top of each other. Its lines share the change out instead.
  if ([item isKindOfClass:[RDLTablix class]]) {
    RDLTablix *tablix = (RDLTablix *)item;
    [self changeStructureOfTablix:tablix
                           action:@"Resize"
                           change:^BOOL {
                             return [RDLTablixStructure setSize:NSMakeSize(newW, newH)
                                                       ofTablix:tablix];
                           }];
    return;
  }
  // A line of no length either way is not a line.
  if (isLine && newW <= 0 && newH <= 0)
    return;
  if (newW == item.width && newH == item.height)
    return;
  [self beginGroup:@"Resize"];
  if ([self shouldRegisterInverseFor:item token:@"size"])
    [[self undoProxy] resizeItem:item toWidth:item.width height:item.height];
  item.width = newW;
  item.height = newH;
  [self endGroup];
  [self noteChange:[RDLChange itemChange:item keys:@[ @"width", @"height" ] bandKey:nil]];
}

#pragma mark - Page setup

// The body's width for the page as it now is: what the side margins leave,
// less the gaps between columns, shared among them.
- (void)fitBodyWidth {
  RDLReport *report = self.document.report;
  RDLPage *page = report.page;
  NSInteger columns = MAX(page.columns, (NSInteger)1);
  CGFloat across = page.pageWidth - page.leftMargin - page.rightMargin;
  CGFloat width = (across - (CGFloat)(columns - 1) * page.columnSpacing) / (CGFloat)columns;
  if (width > 0 && fabs(width - report.width) > 1e-9)
    [self setReportValue:@(width) forKeyPath:@"width"];
}

- (void)setPageWidth:(CGFloat)width height:(CGFloat)height {
  RDLReport *report = self.document.report;
  if (report == nil || width <= 0 || height <= 0)
    return;
  [self beginGroup:@"Page Size"];
  [self setReportValue:@(width) forKeyPath:@"page.pageWidth"];
  [self setReportValue:@(height) forKeyPath:@"page.pageHeight"];
  [self fitBodyWidth];
  [self endGroup];
}

- (void)setUniformMargin:(CGFloat)margin {
  RDLReport *report = self.document.report;
  if (report == nil)
    return;
  [self beginGroup:@"Margins"];
  for (NSString *edge in @[ @"leftMargin", @"rightMargin", @"topMargin", @"bottomMargin" ])
    [self setReportValue:@(margin) forKeyPath:[@"page." stringByAppendingString:edge]];
  [self fitBodyWidth];
  [self endGroup];
}

- (void)setMargin:(CGFloat)margin forEdge:(RDLBoxEdge)edge {
  RDLReport *report = self.document.report;
  NSString *key = edge == RDLBoxEdgeLeft     ? @"page.leftMargin"
                  : edge == RDLBoxEdgeRight  ? @"page.rightMargin"
                  : edge == RDLBoxEdgeTop    ? @"page.topMargin"
                  : edge == RDLBoxEdgeBottom ? @"page.bottomMargin"
                                             : nil;
  if (report == nil || key == nil || margin < 0 ||
      fabs([[report valueForKeyPath:key] doubleValue] - margin) < 1e-9)
    return;
  [self beginGroup:@"Margin"];
  [self setReportValue:@(margin) forKeyPath:key];
  [self fitBodyWidth];
  [self endGroup];
}

- (void)setColumns:(NSInteger)columns spacing:(CGFloat)spacing {
  RDLReport *report = self.document.report;
  NSInteger count = MAX(columns, (NSInteger)1);
  if (report == nil || spacing < 0 ||
      (report.page.columns == count && fabs(report.page.columnSpacing - spacing) < 1e-9))
    return;
  [self beginGroup:@"Columns"];
  [self setReportValue:@(count) forKeyPath:@"page.columns"];
  [self setReportValue:@(spacing) forKeyPath:@"page.columnSpacing"];
  [self fitBodyWidth];
  [self endGroup];
}

- (void)setPageBackgroundColor:(NSString *)color {
  RDLReport *report = self.document.report;
  NSString *wanted = [color length] ? color : nil;
  RDLStyle *style = report.page.style;
  if (report == nil || wanted == style.backgroundColor || [wanted isEqualToString:style.backgroundColor])
    return;
  [self beginGroup:@"Page Background"];
  if (style == nil && wanted) {
    style = [[RDLStyle alloc] init];
    // A bare style: it states nothing but what is set on it.
    [self setReportValue:style forKeyPath:@"page.style"];
  }
  [self setReportValue:wanted forKeyPath:@"page.style.backgroundColor"];
  [self endGroup];
}

@end
