#import "RDLCanvasInteraction.h"
#import "RDLOutlineView.h"
#import "RDLPageGeometry.h"
#import "RDLEditingContext.h"
#import "RDLCompatibility.h"
#import "RDLSnapGuides.h"

@implementation RDLCanvasInteraction {
  RDLEditingContext *_ctx;
  NSView *_hostView;
  // Positions are computed from the drag's start values to avoid accumulating rounding error.
  NSString *_dragKind; // move, se, e, s, tabcol
  NSPoint _dragStart;
  BOOL _dragActive; // past the slop threshold
  BOOL _dragGroupOpen; // this drag opened an undo group it must close
  BOOL _notAllowed;
  CGFloat _origLeft, _origTop, _origW, _origH;
  NSUInteger _dragColIndex;
  // Drop targets are computed against the grid as it was when the drag began.
  RDLTablix *_dragTablix;
  NSInteger _dragColumnTarget;
  NSRect _dragTablixRect;
  CGFloat _origColW;
  BOOL _nudging;
  RDLItem *_hoverTablix;
  NSInteger _hoverRow;
  NSInteger _hoverCol;
  // A double-click's edit starts on mouse-up (see -mouseUp:).
  RDLItem *_pendingEditItem;
  NSPoint _pendingEditPoint;
  NSArray<RDLItem *> *_dragItems;
  NSArray<NSValue *> *_dragOrigins;
  NSRect _marqueeRect;
  NSString *_marqueeBand;
  BOOL _marqueeAdds;
  NSArray<NSValue *> *_guides;
  NSArray<NSValue *> *_neighbours;
  // Neighbours are in canvas coordinates; an item's Left/Top are its band's.
  NSRect _dragRect;
}

// In model points.
static const CGFloat kRDLSnapTolerance = 5.0;

// In inches; keeps a grip dragged past the far edge from inverting the item.
static const CGFloat kRDLLeastItemSize = 0.05;

// A line stays horizontal or vertical: the axis it ran along is kept, the other flattened.
static NSRect RDLRuleFromBox(NSRect now, NSRect was) {
  BOOL wasVertical = NSHeight(was) > NSWidth(was);
  BOOL vertical = NSWidth(was) == 0 && NSHeight(was) == 0 ? NSHeight(now) > NSWidth(now) : wasVertical;
  if (vertical)
    now.size.width = 0;
  else
    now.size.height = 0;
  return now;
}

static BOOL RDLEventToggles(NSEvent *event) {
  return ([event modifierFlags] & (NSShiftKeyMask | NSCommandKeyMask)) != 0;
}

- (instancetype)initWithContext:(RDLEditingContext *)context hostView:(NSView *)hostView {
  self = [super init];
  if (self) {
    _ctx = context;
    _hostView = hostView;
    _dragColumnTarget = -1;
    _hoverRow = -1;
    _hoverCol = -1;
  }
  return self;
}

- (RDLItem *)hoverTablix {
  return _hoverTablix;
}

- (NSInteger)hoverRow {
  return _hoverRow;
}

- (NSInteger)hoverColumn {
  return _hoverCol;
}

- (void)mouseDown:(NSEvent *)event {
  NSPoint p = RDLModelPointFromView([_hostView convertPoint:[event locationInWindow] fromView:nil],
                                    _ctx.zoom);
  [_host interactionCommitEditing];
  // Cocoa does not focus a view on click by itself.
  [[_hostView window] makeFirstResponder:_hostView];

  NSString *kind = nil;
  NSString *bandKey = nil;
  NSRect itemRect = NSZeroRect;
  // Column borders are hit before cell contents, or a full table's borders were unreachable.
  RDLTablix *engaged = [_ctx engagedTablix];
  NSRect engagedRect = NSZeroRect;
  NSUInteger engagedBorder = 0;
  if (engaged != nil && [[_host interactionGeometry] findRectOfItem:engaged rect:&engagedRect] &&
      [RDLTablixGeometry tablix:engaged itemRect:engagedRect columnBorderAtPoint:p column:&engagedBorder]) {
    _dragKind = @"tabcol";
    _dragActive = NO;
    _dragStart = p;
    _dragColIndex = engagedBorder;
    _origColW = engaged.tablixBody.columns[engagedBorder].width;
    _pendingEditItem = nil;
    return;
  }
  RDLItem *hit = [[_host interactionGeometry] itemAtPoint:p kind:&kind bandKey:&bandKey rect:&itemRect];
  if (hit) {
    NSUInteger gridRow = 0, gridCol = 0;
    if (hit == [_ctx engagedTablix] &&
        [RDLTablixGeometry tablix:(RDLTablix *)hit
                         itemRect:itemRect
                            point:p
                              row:&gridRow
                           column:&gridCol] &&
        [RDLTablixGeometry itemOf:(RDLTablix *)hit inRow:gridRow column:gridCol] == nil) {
      [_ctx.selection selectCellOfTablix:(RDLTablix *)hit
                                     row:(NSInteger)gridRow
                                  column:(NSInteger)gridCol
                           inBandWithKey:bandKey];
      _dragKind = nil;
      return;
    }
    if (RDLEventToggles(event)) {
      [_ctx.selection toggleItem:hit inBandWithKey:bandKey];
      _dragKind = nil;
      _pendingEditItem = nil;
      return;
    }
    BOOL movingGroup = [_ctx.selection isSelectedItem:hit] && [_ctx.selection.items count] > 1 &&
                       [kind isEqualToString:RDLHandleMove];
    if (!movingGroup)
      [_ctx.selection selectItem:hit inBandWithKey:bandKey];
    if ([event clickCount] >= 2) {
      _dragKind = nil;
      _pendingEditItem = hit;
      _pendingEditPoint = p;
      return;
    }
    _pendingEditItem = nil;
    // MS-RDL ignores a cell item's own box, so it is selected, not dragged.
    if ([kind isEqualToString:RDLHandleCell]) {
      _dragKind = nil;
      return;
    }
    // Report Builder's column handles: dragging one moves the column.
    NSUInteger handleColumn = 0;
    if ([hit isKindOfClass:[RDLTablix class]] &&
        [RDLTablixGeometry tablix:(RDLTablix *)hit
                         itemRect:itemRect
              handleColumnAtPoint:p
                           column:&handleColumn]) {
      if ([RDLTablixGeometry tablix:(RDLTablix *)hit columnIsMovable:handleColumn]) {
        _dragKind = @"tabmove";
        _dragActive = NO;
        _dragStart = p;
        _dragColIndex =
            (NSUInteger)[RDLTablixGeometry bodyColumnOf:(RDLTablix *)hit
                                          forGridColumn:handleColumn];
        _dragTablixRect = itemRect;
        _dragTablix = (RDLTablix *)hit;
        return;
      }
      _dragKind = nil;
      _notAllowed = YES;
      [[NSCursor operationNotAllowedCursor] push];
      return;
    }
    NSUInteger borderCol = 0;
    if ([hit isKindOfClass:[RDLTablix class]] &&
        [RDLTablixGeometry tablix:(RDLTablix *)hit
                         itemRect:itemRect
              columnBorderAtPoint:p
                           column:&borderCol]) {
      _dragKind = @"tabcol";
      _dragActive = NO;
      _dragStart = p;
      _dragColIndex = borderCol;
      _origColW = ((RDLTablix *)hit).tablixBody.columns[borderCol].width;
      return;
    }
    _dragKind = kind;
    _dragActive = NO;
    _dragStart = p;
    _origLeft = hit.left;
    _origTop = hit.top;
    _origW = hit.width;
    _origH = hit.height;
    _dragItems = [_ctx.selection.items copy] ?: @[];
    _neighbours = [[_host interactionGeometry] rectsInBandWithKey:bandKey besides:_dragItems];
    _dragRect = itemRect;
    NSMutableArray<NSValue *> *origins = [NSMutableArray array];
    for (RDLItem *item in _dragItems)
      [origins addObject:[NSValue valueWithPoint:NSMakePoint(item.left, item.top)]];
    _dragOrigins = origins;
    return;
  }

  NSString *band = [[_host interactionGeometry] bandKeyAtPoint:p];
  _marqueeAdds = RDLEventToggles(event);
  if (!_marqueeAdds) {
    if (band)
      [_ctx.selection selectBandWithKey:band];
    else
      [_ctx.selection selectReport];
  }
  _dragKind = band ? RDLDragMarquee : nil;
  _marqueeBand = band;
  _marqueeRect = NSZeroRect;
  _dragStart = p;
  _pendingEditItem = nil;
}

- (void)mouseDragged:(NSEvent *)event {
  if (_dragKind == nil)
    return;
  NSPoint p = RDLModelPointFromView([_hostView convertPoint:[event locationInWindow] fromView:nil],
                                    _ctx.zoom);
  if (!_dragActive) {
    // Slop threshold: double-click jiggle must not move the item.
    if (fabs(p.x - _dragStart.x) < 3 && fabs(p.y - _dragStart.y) < 3)
      return;
    _dragActive = YES;
    _pendingEditItem = nil;
    // An unclosed group leaves the undo manager nested and the next undo throws.
    _dragGroupOpen = ![_dragKind isEqualToString:@"tabmove"] &&
                     ![_dragKind isEqualToString:RDLDragMarquee];
    if (_dragGroupOpen)
      [_ctx.editor beginGroup:@"Move"];
  }
  CGFloat dx = (p.x - _dragStart.x) / RDLPointsPerInch;
  CGFloat dy = (p.y - _dragStart.y) / RDLPointsPerInch;
  if ([_dragKind isEqualToString:RDLDragMarquee]) {
    _marqueeRect = RDLRectBetween(_dragStart, p);
    [_host interactionNeedsRedraw];
  } else if ([_dragKind isEqualToString:@"move"]) {
    NSRect wanted = NSOffsetRect(_dragRect, dx * RDLPointsPerInch, dy * RDLPointsPerInch);
    RDLSnapResult *snap = RDLSnapMovedRect(wanted, _neighbours, kRDLSnapTolerance);
    _guides = snap.guides;
    CGFloat sdx = dx + (NSMinX(snap.rect) - NSMinX(wanted)) / RDLPointsPerInch;
    CGFloat sdy = dy + (NSMinY(snap.rect) - NSMinY(wanted)) / RDLPointsPerInch;
    for (NSUInteger i = 0; i < [_dragItems count] && i < [_dragOrigins count]; i++) {
      NSPoint was = [_dragOrigins[i] pointValue];
      [_ctx.editor moveItem:_dragItems[i] toLeft:was.x + sdx top:was.y + sdy];
    }
    [_host interactionNeedsRedraw];
  }
  else if ([RDLHandleKinds() containsObject:_dragKind]) {
    NSRect was = NSMakeRect(_origLeft, _origTop, _origW, _origH);
    BOOL isLine = [[_ctx selectedItem] isKindOfClass:[RDLLine class]];
    NSRect now = RDLRectResizedByHandle(was, _dragKind, NSMakeSize(dx, dy),
                                        isLine ? 0 : kRDLLeastItemSize);
    if (isLine)
      now = RDLRuleFromBox(now, was);
    NSRect inCanvas = NSMakeRect(NSMinX(_dragRect) + (NSMinX(now) - _origLeft) * RDLPointsPerInch,
                                 NSMinY(_dragRect) + (NSMinY(now) - _origTop) * RDLPointsPerInch,
                                 NSWidth(now) * RDLPointsPerInch, NSHeight(now) * RDLPointsPerInch);
    RDLSnapResult *snap = RDLSnapSizedRect(inCanvas, _dragKind, _neighbours, kRDLSnapTolerance);
    _guides = snap.guides;
    now = NSMakeRect(_origLeft + (NSMinX(snap.rect) - NSMinX(_dragRect)) / RDLPointsPerInch,
                     _origTop + (NSMinY(snap.rect) - NSMinY(_dragRect)) / RDLPointsPerInch,
                     NSWidth(snap.rect) / RDLPointsPerInch, NSHeight(snap.rect) / RDLPointsPerInch);
    RDLItem *item = [_ctx selectedItem];
    if (NSMinX(now) != NSMinX(was) || NSMinY(now) != NSMinY(was))
      [_ctx.editor moveItem:item toLeft:NSMinX(now) top:NSMinY(now)];
    [_ctx.editor resizeItem:item toWidth:NSWidth(now) height:NSHeight(now)];
  } else if ([_dragKind isEqualToString:@"tabmove"]) {
    // Nothing is committed until the drop, so the move is one undo step.
    NSUInteger target = 0;
    _dragColumnTarget = [RDLTablixGeometry tablix:_dragTablix
                                         itemRect:_dragTablixRect
                                dropColumnAtPoint:p
                                           column:&target]
                            ? (NSInteger)target
                            : -1;
    [_host interactionNeedsRedraw];
  } else if ([_dragKind isEqualToString:@"tabcol"])
    [_ctx.editor setTablixColumn:_dragColIndex
                           width:[RDLEditor snap:_origColW + dx]
                        ofTablix:(RDLTablix *)[_ctx selectedItem]];
}

- (void)mouseUp:(NSEvent *)event {
  if ([_dragKind isEqualToString:RDLDragMarquee]) {
    NSArray<RDLItem *> *caught = _dragActive ? [[_host interactionGeometry]
                                                   itemsIntersectingRect:_marqueeRect
                                                           inBandWithKey:_marqueeBand]
                                             : @[];
    if ([caught count]) {
      NSMutableArray<RDLItem *> *items =
          _marqueeAdds ? [_ctx.selection.items mutableCopy] : [NSMutableArray array];
      for (RDLItem *item in caught)
        if ([items indexOfObjectIdenticalTo:item] == NSNotFound)
          [items addObject:item];
      [_ctx.selection selectItems:items inBandWithKey:_marqueeBand];
    }
    _dragKind = nil;
    _dragActive = NO;
    _marqueeRect = NSZeroRect;
    [_host interactionNeedsRedraw];
    return;
  }
  if (_notAllowed) {
    [NSCursor pop];
    _notAllowed = NO;
  }
  _dragColumnTarget = -1;
  if (_dragGroupOpen) {
    [_ctx.editor endGroup];
    _dragGroupOpen = NO;
  }
  if ([_dragKind isEqualToString:@"tabmove"] && _dragActive) {
  NSPoint p = RDLModelPointFromView([_hostView convertPoint:[event locationInWindow] fromView:nil],
                                    _ctx.zoom);
    RDLTablix *tablix = (RDLTablix *)[_ctx selectedItem];
    NSUInteger target = 0;
    if ([tablix isKindOfClass:[RDLTablix class]] &&
        [RDLTablixGeometry tablix:tablix
                         itemRect:_dragTablixRect
                 dropColumnAtPoint:p
                           column:&target]) {
      NSInteger body = [RDLTablixGeometry bodyColumnOf:tablix forGridColumn:target];
      if (body >= 0)
        [_ctx.editor moveTablixColumnAtIndex:_dragColIndex
                                     toIndex:(NSUInteger)body
                                    ofTablix:tablix];
    }
    _dragKind = nil;
    _dragActive = NO;
    [_host interactionNeedsRedraw];
    return;
  }
  _dragKind = nil;
  _dragActive = NO;
  if ([_guides count]) {
    _guides = @[];
    [_host interactionNeedsRedraw];
  }
  if (_pendingEditItem && [event clickCount] >= 2) {
    // Starting a field editor inside mouseDown: is unreliable on Cocoa; the report may also have changed since.
    RDLItem *hit = _pendingEditItem;
    _pendingEditItem = nil;
    NSRect r;
    if ([[_host interactionGeometry] findRectOfItem:hit rect:&r])
      [_host interactionBeginEditingItem:hit itemRect:r point:_pendingEditPoint];
  }
}

- (BOOL)handleKeyDown:(NSEvent *)event {
  NSString *ch = [event charactersIgnoringModifiers];
  unichar c0 = [ch length] ? [ch characterAtIndex:0] : 0;
  if (c0 >= NSUpArrowFunctionKey && c0 <= NSRightArrowFunctionKey) {
    if ([self nudgeWithKey:c0 shift:([event modifierFlags] & NSShiftKeyMask) != 0])
      return YES;
  }
  if ([ch isEqualToString:@"\r"] || [ch isEqualToString:@"\n"]) {
    RDLItem *it = [_ctx selectedItem];
    NSRect r;
    if (it && [[_host interactionGeometry] findRectOfItem:it rect:&r]) {
      [_host interactionBeginEditingItem:it
                                itemRect:r
                                   point:NSMakePoint(NSMinX(r) + 1, NSMinY(r) + 1)];
      return YES;
    }
  }
  if (RDLIsDeleteKeyEvent(event)) {
    [_ctx deleteSelectedItem];
    return YES;
  }
  return NO;
}

- (BOOL)nudgeWithKey:(unichar)key shift:(BOOL)shift {
  NSArray<RDLItem *> *items = _ctx.selection.items;
  RDLItem *it = [_ctx selectedItem];
  if (it == nil)
    return NO;
  CGFloat step = 0.05;
  CGFloat dx = key == NSLeftArrowFunctionKey ? -step
                                             : (key == NSRightArrowFunctionKey ? step : 0);
  CGFloat dy = key == NSUpArrowFunctionKey ? -step
                                           : (key == NSDownArrowFunctionKey ? step : 0);
  if (!_nudging) {
    _nudging = YES;
    [_ctx.editor beginGroup:shift ? @"Resize" : @"Move"];
    // Panes are told once on key-up: on GNUstep, refreshing them per repeat lagged behind the repeats.
    [_ctx.editor beginCoalescingChanges];
  }
  [NSObject cancelPreviousPerformRequestsWithTarget:self
                                           selector:@selector(endNudge)
                                             object:nil];
  [self performSelector:@selector(endNudge) withObject:nil afterDelay:0.5];
  for (RDLItem *item in items) {
    if (shift)
      [_ctx.editor resizeItem:item toWidth:item.width + dx height:item.height + dy];
    else
      [_ctx.editor moveItem:item toLeft:item.left + dx top:item.top + dy];
  }
  [_host interactionNeedsRedraw];
  return YES;
}

- (void)endNudge {
  if (_nudging) {
    _nudging = NO;
    [_ctx.editor endCoalescingChanges];
    [_ctx.editor endGroup];
  }
}

- (void)mouseExited {
  [[NSCursor arrowCursor] set];
  if (_hoverTablix == nil)
    return;
  _hoverTablix = nil;
  _hoverRow = -1;
  _hoverCol = -1;
  [_host interactionNeedsRedraw];
}

- (void)mouseMoved:(NSEvent *)event {
  NSPoint p = RDLModelPointFromView([_hostView convertPoint:[event locationInWindow] fromView:nil],
                                    _ctx.zoom);
  RDLItem *hoverTab = nil;
  NSInteger hoverRow = -1, hoverCol = -1;
  BOOL onBorder = NO;

  // The first click on an unselected tablix selects the whole region, so it offers no cell hover.
  RDLTablix *engaged = [_ctx engagedTablix];
  NSArray *rects = nil;
  NSArray *tablixes = [[_host interactionGeometry] tablixItemsWithRects:&rects];
  for (NSUInteger i = 0; i < [tablixes count]; i++) {
    RDLTablix *it = tablixes[i];
    if (it != engaged)
      continue;
    NSRect ir = [rects[i] rectValue];
    NSUInteger bc = 0;
    if ([RDLTablixGeometry tablix:it itemRect:ir columnBorderAtPoint:p column:&bc]) {
      onBorder = YES;
      break;
    }
    NSUInteger row = 0, column = 0;
    if ([RDLTablixGeometry tablix:it itemRect:ir point:p row:&row column:&column]) {
      hoverTab = it;
      hoverRow = (NSInteger)row;
      hoverCol = (NSInteger)column;
      break;
    }
  }

  [onBorder ? [NSCursor resizeLeftRightCursor] : [NSCursor arrowCursor] set];
  if (hoverTab != _hoverTablix || hoverRow != _hoverRow || hoverCol != _hoverCol) {
    _hoverTablix = hoverTab;
    _hoverRow = hoverRow;
    _hoverCol = hoverCol;
    [_host interactionNeedsRedraw];
  }
}

@end
