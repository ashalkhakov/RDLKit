#import "RDLTablixStructure.h"
#import "RDLCanvasView.h"
#import "RDLInsertPalette.h"
#import "RDLItemFactory.h"
#import "RDLChange.h"
#import "RDLPageGeometry.h"
#import "RDLSelection.h"
#import "RDLCanvasRenderer.h"
#import "RDLInPlaceEditor.h"
#import "RDLCanvasInteraction.h"
#import "RDLEditingContext.h"
#import "RDLCompatibility.h"
#import "RDLExpressionHelper.h"
#import "RDLRichTextEditor.h"
#import "RDLGroupPropertiesEditor.h"
#import "RDLExpressionEditor.h"
#import "RDLMenuTemplates.h"
#import "RDLKitUIBundle.h"
#import <objc/runtime.h>  // sel_isEqual

// What a tablix menu command acts on, carried by its menu item.
@interface RDLTablixCommand : NSObject
@property (nonatomic, strong) RDLTablix *tablix;
@property (nonatomic, assign) NSUInteger column;
@property (nonatomic, assign) NSUInteger row;
@property (nonatomic, assign) NSUInteger cellRow;
@property (nonatomic, assign) NSUInteger cellColumn;
@property (nonatomic, strong) RDLTablixMember *member;
@property (nonatomic, assign) RDLTablixAxis axis;
@property (nonatomic, assign) RDLGroupPlacement placement;
// nil to ask.
@property (nonatomic, copy) NSString *expression;
// A total's side, and whether a deleted group's rows or columns go with it.
@property (nonatomic, assign) BOOL after;
@property (nonatomic, assign) BOOL withLines;
@property (nonatomic, copy) NSString *settingKey;
@property (nonatomic, strong) id settingValue;
@end

@implementation RDLTablixCommand
- (id)copyWithZone:(NSZone *)zone {
  RDL_UNUSED(zone);
  RDLTablixCommand *c = [[RDLTablixCommand alloc] init];
  c.tablix = _tablix;
  c.column = _column;
  c.row = _row;
  c.cellRow = _cellRow;
  c.cellColumn = _cellColumn;
  c.member = _member;
  c.axis = _axis;
  c.placement = _placement;
  c.expression = _expression;
  c.after = _after;
  c.withLines = _withLines;
  c.settingKey = _settingKey;
  c.settingValue = _settingValue;
  return c;
}
@end

// Tags as RDLCanvasMenus.xib gives them.
typedef NS_ENUM(NSInteger, RDLTablixMenuTag) {
  RDLTablixMenuInsertColumnBefore = 1,
  RDLTablixMenuInsertColumnAfter = 2,
  RDLTablixMenuDeleteColumn = 3,
  RDLTablixMenuThisColumn = 4,
  RDLTablixMenuMergeRight = 10,
  RDLTablixMenuMergeDown = 11,
  RDLTablixMenuSplitCell = 12,
  RDLTablixMenuInsertRowAbove = 20,
  RDLTablixMenuInsertRowBelow = 21,
  RDLTablixMenuDeleteRow = 22,
  RDLTablixMenuThisRow = 23,
  RDLTablixMenuRowGroup = 30,
  RDLTablixMenuColumnGroup = 31,
  RDLTablixMenuShowGrandTotal = 40,
  RDLTablixMenuHideGrandTotal = 41,
  RDLTablixMenuEditRichText = 50,
  // In a Row Group or Column Group submenu.
  RDLTablixMenuAddParentGroup = 100,
  RDLTablixMenuAddChildGroup = 101,
  RDLTablixMenuAddGroupBefore = 102,
  RDLTablixMenuAddGroupAfter = 103,
  RDLTablixMenuAddTotalBefore = 110,
  RDLTablixMenuAddTotalAfter = 111,
  RDLTablixMenuDeleteGroup = 120,
  RDLTablixMenuDeleteGroupAndLines = 121,
  RDLTablixMenuGroupProperties = 130,
  // In a This Row or This Column submenu.
  RDLTablixMenuRepeatOnNewPage = 200,
  RDLTablixMenuHideIfNoRows = 201,
  RDLTablixMenuFixedData = 202,
  RDLTablixMenuKeepWithNoGroup = 210,
  RDLTablixMenuKeepWithGroupBefore = 211,
  RDLTablixMenuKeepWithGroupAfter = 212,
};

@interface RDLCanvasView () <RDLInPlaceEditorHost, RDLCanvasInteractionHost>
@property (nonatomic, strong) RDLPageGeometry *geometry;
@property (nonatomic, strong) RDLCanvasRenderer *renderer;
@property (nonatomic, strong) RDLCanvasOverlay *overlay;
@property (nonatomic, strong) RDLInPlaceEditor *inPlaceEditor;
@property (nonatomic, strong) RDLCanvasInteraction *interaction;
@property (nonatomic, strong) IBOutlet NSMenu *tablixMenuTemplate;
@end

@implementation RDLCanvasView {
  // GNUstep has no NSTrackingArea; the classic tracking rect must be re-registered when the frame changes.
  NSTrackingRectTag _hoverTrackingTag;
}

- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context {
  self = [super initWithFrame:frame];
  if (self)
    [self setContext:context];
  return self;
}

- (void)setContext:(RDLEditingContext *)context {
  [self registerForPaletteDrops];
  if (_context == context)
    return;
  // Only this name: a blanket removal also drops what its text views registered for it as delegate.
  [[NSNotificationCenter defaultCenter] removeObserver:self name:RDLDocumentDidChangeNotification object:nil];
  [[NSNotificationCenter defaultCenter] removeObserver:self name:RDLSelectionDidChangeNotification object:nil];
  [[NSNotificationCenter defaultCenter] removeObserver:self name:RDLViewStateDidChangeNotification object:nil];
  _context = context;
  [self registerForPaletteDrops];
  if (context == nil)
    return;
  _renderer = [[RDLCanvasRenderer alloc] initWithContext:context];
  _overlay = [[RDLCanvasOverlay alloc] init];
  _inPlaceEditor = [[RDLInPlaceEditor alloc] initWithContext:context hostView:self];
  _inPlaceEditor.host = self;
  _interaction = [[RDLCanvasInteraction alloc] initWithContext:context hostView:self];
  _interaction.host = self;
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
  [nc addObserver:self
         selector:@selector(documentDidChange:)
             name:RDLDocumentDidChangeNotification
           object:context.document];
  [nc addObserver:self
         selector:@selector(selectionDidChange:)
             name:RDLSelectionDidChangeNotification
           object:context.selection];
  [nc addObserver:self
         selector:@selector(viewStateDidChange:)
             name:RDLViewStateDidChangeNotification
           object:context];
  [self sizeToPage];
  [self setNeedsDisplay:YES];
}

- (void)dealloc {
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)documentDidChange:(NSNotification *)note {
  RDLChange *change = [note userInfo][RDLChangeKey];
  if ([change affectsLayout])
    [self sizeToPage];
  else
    [self invalidateGeometry];
  [self setNeedsDisplay:YES];
}

- (void)selectionDidChange:(NSNotification *)note {
  RDL_UNUSED(note);
  [self setNeedsDisplay:YES];
}

- (void)viewStateDidChange:(NSNotification *)note {
  RDL_UNUSED(note);
  [self sizeToPage];
  [self setNeedsDisplay:YES];
}

#pragma mark - Dropping a binding from the palette

- (void)registerForPaletteDrops {
  [self registerForDraggedTypes:@[ RDLPaletteDragType ]];
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)info {
  return [[info draggingPasteboard] propertyListForType:RDLPaletteDragType] ? NSDragOperationCopy
                                                                            : NSDragOperationNone;
}

- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)info {
  return [self draggingEntered:info];
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)info {
  NSDictionary *binding = [[info draggingPasteboard] propertyListForType:RDLPaletteDragType];
  return [self dropBinding:binding
                   atPoint:[self convertPoint:[info draggingLocation] fromView:nil]];
}

- (BOOL)dropBinding:(NSDictionary *)binding atPoint:(NSPoint)p {
  NSString *expression = binding[RDLPaletteExpressionKey];
  if ([expression length] == 0)
    return NO;
  if ([self dropBinding:binding intoCellAtPoint:p])
    return YES;

  // A drop outside every band is refused rather than guessed at.
  RDLPageGeometry *geometry = [self geometry];
  RDLBandFrame *target = nil;
  for (RDLBandFrame *frame in geometry.bandFrames)
    if (NSPointInRect(p, frame.frame))
      target = frame;
  if (target == nil)
    return NO;

  // `p` is already in model space, so only points per inch remain.
  CGFloat left = (p.x - NSMinX(target.frame)) / RDLPointsPerInch;
  CGFloat top = (p.y - NSMinY(target.frame)) / RDLPointsPerInch;

  RDLTextbox *box = [[RDLTextbox alloc] init];
  box.name = [_context.report itemNameWithPrefix:binding[RDLPaletteLabelKey] ?: @"Field" besides:nil];
  [RDLItemFactory applyDefaultsTo:box report:_context.report];
  box.value = [RDLValue valueWithSource:expression];
  box.left = MAX(0, [RDLEditor snap:left]);
  box.top = MAX(0, [RDLEditor snap:top]);
  [_context.editor addItem:box into:target.band.items bandKey:target.bandKey];
  [_context.selection selectItem:box inBandWithKey:target.bandKey];
  return YES;
}

// NO when no cell under the pointer can take it, so the drop lands in the band.
- (BOOL)dropBinding:(NSDictionary *)binding intoCellAtPoint:(NSPoint)p {
  RDLPageGeometry *geometry = [self geometry];
  NSArray<NSValue *> *rects = nil;
  NSArray<RDLItem *> *tablixes = [geometry tablixItemsWithRects:&rects];
  for (NSUInteger i = 0; i < [tablixes count]; i++) {
    RDLTablix *tablix = (RDLTablix *)tablixes[i];
    NSUInteger row = 0, column = 0;
    if (![RDLTablixGeometry tablix:tablix
                          itemRect:[rects[i] rectValue]
                             point:p
                               row:&row
                            column:&column])
      continue;
    return [self bind:binding toCellAtRow:row column:column ofTablix:tablix];
  }
  return NO;
}

- (BOOL)bind:(NSDictionary *)binding
    toCellAtRow:(NSUInteger)row
         column:(NSUInteger)column
       ofTablix:(RDLTablix *)tablix {
  RDLTablixCell *cell = [RDLTablixGeometry cellOf:tablix inRow:row column:column];
  if (cell == nil)
    return NO;
  NSString *expression = binding[RDLPaletteExpressionKey];
  NSString *label = binding[RDLPaletteLabelKey] ?: @"Field";
  RDLItem *held = cell.item;
  // A list is a one-cell tablix holding the rectangle it repeats; drops belong in that rectangle.
  if ([held isKindOfClass:[RDLRectangle class]])
    return [self bind:binding intoRectangle:(RDLRectangle *)held];
  if (held != nil && ![held isKindOfClass:[RDLTextbox class]])
    return NO;

  [_context.editor beginGroup:@"Bind Cell"];
  if (held == nil) {
    RDLTextbox *box = [[RDLTextbox alloc] init];
    box.name = [_context.report itemNameWithPrefix:label besides:nil];
    [RDLItemFactory applyDefaultsTo:box report:_context.report];
    box.value = [RDLValue valueWithSource:expression];
    [_context.editor setItem:box inCell:cell ofTablix:tablix];
    held = box;
  } else {
    [_context.editor setPlainValue:expression ofItem:held];
  }
  [self nameColumnAbove:row column:column ofTablix:tablix as:label];
  [_context.editor endGroup];
  [_context.selection selectItem:held inBandWithKey:_context.selection.bandKey];
  return YES;
}

- (BOOL)bind:(NSDictionary *)binding intoRectangle:(RDLRectangle *)box {
  NSString *expression = binding[RDLPaletteExpressionKey];
  NSString *label = binding[RDLPaletteLabelKey] ?: @"Field";
  RDLTextbox *made = [[RDLTextbox alloc] init];
  made.name = [_context.report itemNameWithPrefix:label besides:nil];
  [RDLItemFactory applyDefaultsTo:made report:_context.report];
  made.value = [RDLValue valueWithSource:expression];
  made.left = 0;
  CGFloat top = 0;
  for (RDLItem *sibling in box.items)
    top = MAX(top, sibling.top + sibling.height);
  made.top = top;
  if (made.width > box.width && box.width > 0)
    made.width = box.width;
  [_context.editor beginGroup:@"Bind Cell"];
  [_context.editor addItem:made into:box.items bandKey:_context.selection.bandKey];
  [_context.editor endGroup];
  [_context.selection selectItem:made inBandWithKey:_context.selection.bandKey];
  return YES;
}

// Only an empty heading is named, in the same undo step as the binding.
- (void)nameColumnAbove:(NSUInteger)row column:(NSUInteger)column ofTablix:(RDLTablix *)tablix as:(NSString *)label {
  if (row == 0)
    return;
  RDLItem *above = [RDLTablixGeometry itemOf:tablix inRow:row - 1 column:column];
  if (![above isKindOfClass:[RDLTextbox class]])
    return;
  NSString *heading = [(RDLTextbox *)above textAsWritten];
  if ([[heading stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] length])
    return;
  // The palette's mark on a calculated field is not part of the name.
  NSString *name = [[label componentsSeparatedByString:@"  "] firstObject];
  [_context.editor setPlainValue:name ofItem:above];
}

- (BOOL)isFlipped {
  return YES;
}

- (BOOL)isOpaque {
  return YES;
}

- (BOOL)acceptsFirstResponder {
  return YES;
}

- (void)sizeToPage {
  _geometry = nil;
  // The frame is in view points: the scroll view scrolls it, so it grows with the zoom.
  [self setFrameSize:[RDLPageGeometry canvasSizeForReport:_context.report zoom:_context.zoom]];
}

- (RDLPageGeometry *)geometry {
  if (_geometry == nil)
    _geometry = [RDLPageGeometry geometryForReport:_context.report
                                       paperOrigin:[RDLPageGeometry defaultPaperOrigin]];
  // Set on the way out: the engaged tablix changes with the selection, which doesn't invalidate the geometry.
  _geometry.engagedTablix = [_context engagedTablix];
  _geometry.itemWithHandles = [_context selectedItem];
  return _geometry;
}

- (void)invalidateGeometry {
  _geometry = nil;
}

#pragma mark - Events
// Responder callbacks; the gesture state lives in RDLCanvasInteraction.

- (void)mouseDown:(NSEvent *)event {
  [_interaction mouseDown:event];
}

- (void)mouseDragged:(NSEvent *)event {
  [_interaction mouseDragged:event];
}

- (void)mouseUp:(NSEvent *)event {
  [_interaction mouseUp:event];
}

- (void)mouseMoved:(NSEvent *)event {
  [_interaction mouseMoved:event];
}

- (void)mouseExited:(NSEvent *)event {
  RDL_UNUSED(event);
  [_interaction mouseExited];
}

- (void)keyDown:(NSEvent *)event {
  if (![_interaction handleKeyDown:event])
    [super keyDown:event];
}

#pragma mark - RDLCanvasInteractionHost

- (RDLPageGeometry *)interactionGeometry {
  return [self geometry];
}

- (void)interactionNeedsRedraw {
  [self setNeedsDisplay:YES];
}

- (void)interactionBeginEditingItem:(RDLItem *)item
                           itemRect:(NSRect)itemRect
                              point:(NSPoint)point {
  [_inPlaceEditor beginEditingItem:item itemRect:itemRect point:point];
}

- (void)interactionCommitEditing {
  [_inPlaceEditor commit];
}

#pragma mark - RDLInPlaceEditorHost

- (RDLPageGeometry *)editorGeometry {
  return [self geometry];
}

- (void)editorSessionDidChange {
  [self setNeedsDisplay:YES];
}

- (void)drawRect:(NSRect)dirty {
  RDL_UNUSED(dirty);
  _overlay.hoverTablix = _interaction.hoverTablix;
  _overlay.hoverRow = _interaction.hoverRow;
  _overlay.hoverColumn = _interaction.hoverColumn;
  _overlay.dragTablix = _interaction.dragTablix;
  _overlay.dragColumnTarget = _interaction.dragColumnTarget;
  _overlay.editingItem = _inPlaceEditor.editingItem;
  _overlay.marqueeRect = _interaction.marqueeRect;
  _overlay.guides = _interaction.guides;
  [_renderer drawGeometry:[self geometry] overlay:_overlay bounds:self.bounds];
}

// --- Clipboard & Edit-menu actions (responder chain) ------------------------

- (void)copy:(id)sender {
  RDL_UNUSED(sender);
  [_context copySelectedItem];
}

- (void)cut:(id)sender {
  RDL_UNUSED(sender);
  [_context cutSelectedItem];
}

- (void)paste:(id)sender {
  RDL_UNUSED(sender);
  [_context pasteItem];
}

- (void)duplicate:(id)sender {
  RDL_UNUSED(sender);
  [_context duplicateSelectedItem];
}

- (void)delete:(id)sender {
  RDL_UNUSED(sender);
  [_context deleteSelectedItem];
}

// sel_isEqual, not ==: on GNUstep _cmd is a typed selector and @selector() untyped.
static RDLStackingMove RDLStackingMoveForAction(SEL action) {
  if (sel_isEqual(action, @selector(bringToFront:)))
    return RDLStackingMoveToFront;
  if (sel_isEqual(action, @selector(bringForward:)))
    return RDLStackingMoveForward;
  if (sel_isEqual(action, @selector(sendBackward:)))
    return RDLStackingMoveBackward;
  if (sel_isEqual(action, @selector(sendToBack:)))
    return RDLStackingMoveToBack;
  return RDLStackingMoveUnspecified;
}

- (void)bringToFront:(id)sender {
  RDL_UNUSED(sender);
  [_context moveSelectedItemInStacking:RDLStackingMoveToFront];
}

- (void)bringForward:(id)sender {
  RDL_UNUSED(sender);
  [_context moveSelectedItemInStacking:RDLStackingMoveForward];
}

- (void)sendBackward:(id)sender {
  RDL_UNUSED(sender);
  [_context moveSelectedItemInStacking:RDLStackingMoveBackward];
}

- (void)sendToBack:(id)sender {
  RDL_UNUSED(sender);
  [_context moveSelectedItemInStacking:RDLStackingMoveToBack];
}

static RDLAlignEdge RDLAlignEdgeForAction(SEL action) {
  if (sel_isEqual(action, @selector(alignLeftEdges:)))
    return RDLAlignEdgeLeft;
  if (sel_isEqual(action, @selector(alignHorizontalCenters:)))
    return RDLAlignEdgeHorizontalCenter;
  if (sel_isEqual(action, @selector(alignRightEdges:)))
    return RDLAlignEdgeRight;
  if (sel_isEqual(action, @selector(alignTopEdges:)))
    return RDLAlignEdgeTop;
  if (sel_isEqual(action, @selector(alignVerticalCenters:)))
    return RDLAlignEdgeVerticalCenter;
  if (sel_isEqual(action, @selector(alignBottomEdges:)))
    return RDLAlignEdgeBottom;
  return RDLAlignEdgeUnspecified;
}

static RDLSizeMatch RDLSizeMatchForAction(SEL action) {
  if (sel_isEqual(action, @selector(makeSameWidth:)))
    return RDLSizeMatchWidth;
  if (sel_isEqual(action, @selector(makeSameHeight:)))
    return RDLSizeMatchHeight;
  if (sel_isEqual(action, @selector(makeSameSize:)))
    return RDLSizeMatchBoth;
  return RDLSizeMatchUnspecified;
}

static RDLDistributeAxis RDLDistributeAxisForAction(SEL action) {
  if (sel_isEqual(action, @selector(distributeHorizontally:)))
    return RDLDistributeAxisHorizontal;
  if (sel_isEqual(action, @selector(distributeVertically:)))
    return RDLDistributeAxisVertical;
  return RDLDistributeAxisUnspecified;
}

- (void)arrange:(SEL)action {
  NSArray<RDLItem *> *items = _context.selection.items;
  RDLAlignEdge edge = RDLAlignEdgeForAction(action);
  if (edge != RDLAlignEdgeUnspecified) {
    [_context.editor alignItems:items toEdge:edge];
    return;
  }
  RDLSizeMatch match = RDLSizeMatchForAction(action);
  if (match != RDLSizeMatchUnspecified) {
    [_context.editor sizeItems:items like:match];
    return;
  }
  [_context.editor distributeItems:items along:RDLDistributeAxisForAction(action)];
}

- (void)alignLeftEdges:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:_cmd];
}

- (void)alignHorizontalCenters:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:_cmd];
}

- (void)alignRightEdges:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:_cmd];
}

- (void)alignTopEdges:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:_cmd];
}

- (void)alignVerticalCenters:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:_cmd];
}

- (void)alignBottomEdges:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:_cmd];
}

- (void)makeSameWidth:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:_cmd];
}

- (void)makeSameHeight:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:_cmd];
}

- (void)makeSameSize:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:_cmd];
}

- (void)distributeHorizontally:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:_cmd];
}

- (void)distributeVertically:(id)sender {
  RDL_UNUSED(sender);
  [self arrange:_cmd];
}

- (void)selectAll:(id)sender {
  RDL_UNUSED(sender);
  [_context.selection selectBandWithKey:_context.selection.bandKey];
}

- (BOOL)validateMenuItem:(NSMenuItem *)item {
  SEL a = [item action];
  if (sel_isEqual(a, @selector(copy:)) || sel_isEqual(a, @selector(cut:)) || sel_isEqual(a, @selector(duplicate:)) ||
      sel_isEqual(a, @selector(delete:)))
    return [_context selectedItem] != nil;
  if (sel_isEqual(a, @selector(paste:)))
    return [_context canPaste];
  RDLStackingMove move = RDLStackingMoveForAction(a);
  if (move != RDLStackingMoveUnspecified)
    return [_context canMoveSelectedItemInStacking:move];
  // Three to spread out, since the two at the ends stay put.
  NSArray<RDLItem *> *chosen = _context.selection.items;
  NSUInteger selected = [chosen count];
  // Cell contents are placed by their row and column, so these aren't offered (as in Report Builder).
  BOOL arrangeable = [_context.editor canArrangeItems:chosen];
  if (RDLAlignEdgeForAction(a) != RDLAlignEdgeUnspecified ||
      RDLSizeMatchForAction(a) != RDLSizeMatchUnspecified)
    return selected >= 2 && arrangeable;
  if (RDLDistributeAxisForAction(a) != RDLDistributeAxisUnspecified)
    return selected >= 3 && arrangeable;
  return YES;
}

// --- Tablix context menu -----------------------------------------------------

- (NSMenu *)tablixMenuCopy {
  if (_tablixMenuTemplate == nil) {
    NSNib *nib = [[NSNib alloc] initWithNibNamed:@"RDLCanvasMenus" bundle:RDLKitUIBundle()];
    if (![nib instantiateWithOwner:self topLevelObjects:NULL])
      return nil;
  }
  return RDLMenuCopy(_tablixMenuTemplate);
}

- (NSMenu *)menuForEvent:(NSEvent *)event {
  NSPoint p = RDLModelPointFromView([self convertPoint:[event locationInWindow] fromView:nil],
                                    _context.zoom);
  NSString *bandKey = nil;
  NSRect itemRect = NSZeroRect;
  RDLItem *hit = [[self geometry] itemAtPoint:p kind:NULL bandKey:&bandKey rect:&itemRect];
  if (hit == nil)
    return nil;
  [_context.selection selectItem:hit inBandWithKey:bandKey];
  NSMenu *m = [self tablixMenuCopy];
  RDLTablix *owner = [hit isKindOfClass:[RDLTablix class]] ? (RDLTablix *)hit : [_context.report tablixHoldingItem:hit];
  NSRect ownerRect = itemRect;
  NSUInteger row = 0, gridColumn = 0;
  if (owner != nil && (owner == hit || [[self geometry] findRectOfItem:owner rect:&ownerRect])) {
    BOOL onCell = [RDLTablixGeometry tablix:owner
                                   itemRect:ownerRect
                                      point:p
                                        row:&row
                                     column:&gridColumn];
    [self trimTablixMenu:m
              forGridRow:onCell ? (NSInteger)row : -1
              gridColumn:onCell ? (NSInteger)gridColumn : -1
                  tablix:owner];
  } else {
    for (NSMenuItem *mi in [[m itemArray] copy])
      if ([mi tag] != RDLTablixMenuEditRichText)
        [m removeItem:mi];
  }
  if (owner == hit || ![hit isKindOfClass:[RDLTextbox class]])
    RDLMenuRemoveItemWithTag(m, RDLTablixMenuEditRichText);
  RDLMenuTidySeparators(m);
  return [m numberOfItems] ? m : nil;
}

// -1 for the row or column when the pointer is on neither.
- (NSMenu *)tablixMenuForGridRow:(NSInteger)gridRow gridColumn:(NSInteger)gridColumn item:(RDLTablix *)tab {
  NSMenu *m = [self tablixMenuCopy];
  [self trimTablixMenu:m forGridRow:gridRow gridColumn:gridColumn tablix:tab];
  RDLMenuRemoveItemWithTag(m, RDLTablixMenuEditRichText);
  RDLMenuTidySeparators(m);
  return m;
}

- (void)trimTablixMenu:(NSMenu *)m
            forGridRow:(NSInteger)gridRow
            gridColumn:(NSInteger)gridColumn
                tablix:(RDLTablix *)tab {
  RDLTablixCommand *here = [[RDLTablixCommand alloc] init];
  here.tablix = tab;
  NSInteger col = gridColumn >= 0 ? [RDLTablixGeometry bodyColumnOf:tab forGridColumn:(NSUInteger)gridColumn] : -1;
  NSArray<RDLTablixMember *> *columnLeaves = [tab.columnHierarchy leafMembers];
  RDLTablixMember *columnLeaf = col >= 0 && col < (NSInteger)[columnLeaves count] ? columnLeaves[(NSUInteger)col] : nil;
  if (col >= 0)
    here.column = (NSUInteger)col;
  if (col < 0 || [tab.tablixBody.columns count] <= 1)
    RDLMenuRemoveItemWithTag(m, RDLTablixMenuDeleteColumn);
  if (col < 0) {
    RDLMenuRemoveItemWithTag(m, RDLTablixMenuInsertColumnBefore);
    RDLMenuRemoveItemWithTag(m, RDLTablixMenuInsertColumnAfter);
  }
  [self trimMemberMenuItem:[m itemWithTag:RDLTablixMenuThisColumn]
                 forMember:columnLeaf != nil && [columnLeaf.groupName length] == 0 ? columnLeaf : nil
                      axis:RDLTablixAxisColumns
                    tablix:tab];

  NSInteger bodyRow = gridRow >= 0 ? [RDLTablixGeometry bodyRowOf:tab forGridRow:(NSUInteger)gridRow] : -1;
  NSUInteger mergeRow = 0, mergeColumn = 0;
  BOOL onCell = bodyRow >= 0 && col >= 0 &&
                [tab cellCoveringRow:(NSUInteger)bodyRow column:(NSUInteger)col originRow:&mergeRow originColumn:&mergeColumn];
  here.cellRow = mergeRow;
  here.cellColumn = mergeColumn;
  if (!onCell || ![RDLTablixStructure mergeCellAtRow:mergeRow column:mergeColumn along:RDLTablixAxisColumns inTablix:tab apply:NO])
    RDLMenuRemoveItemWithTag(m, RDLTablixMenuMergeRight);
  if (!onCell || ![RDLTablixStructure mergeCellAtRow:mergeRow column:mergeColumn along:RDLTablixAxisRows inTablix:tab apply:NO])
    RDLMenuRemoveItemWithTag(m, RDLTablixMenuMergeDown);
  RDLTablixCell *merged = onCell ? tab.tablixBody.rows[mergeRow].cells[mergeColumn] : nil;
  if (!(merged.rowSpan > 1 || merged.colSpan > 1))
    RDLMenuRemoveItemWithTag(m, RDLTablixMenuSplitCell);

  NSArray<RDLTablixMember *> *rowLeaves = [tab.rowHierarchy leafMembers];
  RDLTablixMember *leaf = bodyRow >= 0 && bodyRow < (NSInteger)[rowLeaves count] ? rowLeaves[(NSUInteger)bodyRow] : nil;
  if (bodyRow >= 0)
    here.row = (NSUInteger)bodyRow;
  if (bodyRow < 0) {
    RDLMenuRemoveItemWithTag(m, RDLTablixMenuInsertRowAbove);
    RDLMenuRemoveItemWithTag(m, RDLTablixMenuInsertRowBelow);
  }
  if (bodyRow < 0 || [tab.tablixBody.rows count] <= 1 || [leaf.groupName length])
    RDLMenuRemoveItemWithTag(m, RDLTablixMenuDeleteRow);
  [self trimMemberMenuItem:[m itemWithTag:RDLTablixMenuThisRow]
                 forMember:leaf != nil && [leaf.groupName length] == 0 ? leaf : nil
                      axis:RDLTablixAxisRows
                    tablix:tab];

  for (NSNumber *axis in @[ @(RDLTablixAxisRows), @(RDLTablixAxisColumns) ]) {
    RDLTablixAxis a = (RDLTablixAxis)[axis integerValue];
    RDLTablixMember *member = gridRow >= 0 && gridColumn >= 0
                                  ? [RDLTablixGeometry groupMemberOf:tab
                                                             gridRow:(NSUInteger)gridRow
                                                          gridColumn:(NSUInteger)gridColumn
                                                                axis:a]
                                  : nil;
    [self trimGroupMenuItem:[m itemWithTag:a == RDLTablixAxisRows ? RDLTablixMenuRowGroup : RDLTablixMenuColumnGroup]
                  forMember:member
                       axis:a
                     tablix:tab];
  }
  RDLMenuRemoveItemWithTag(m, [RDLTablixStructure tablixHasTotalRow:tab] ? RDLTablixMenuShowGrandTotal
                                                                          : RDLTablixMenuHideGrandTotal);
  for (NSMenuItem *mi in [m itemArray])
    if (![mi hasSubmenu] && ![mi isSeparatorItem])
      [mi setRepresentedObject:here];
}

- (RDLTablixCommand *)commandForMember:(RDLTablixMember *)member axis:(RDLTablixAxis)axis tablix:(RDLTablix *)tab {
  RDLTablixCommand *command = [[RDLTablixCommand alloc] init];
  command.tablix = tab;
  command.member = member;
  command.axis = axis;
  return command;
}

// Report Builder's Advanced Mode settings for a non-group member; each item shows the current state.
- (void)trimMemberMenuItem:(NSMenuItem *)item
                 forMember:(RDLTablixMember *)member
                      axis:(RDLTablixAxis)axis
                    tablix:(RDLTablix *)tab {
  if (item == nil)
    return;
  if (member == nil) {
    [[item menu] removeItem:item];
    return;
  }
  RDLKeepWithGroup keep = member.keepWithGroup;
  for (NSMenuItem *mi in [[item submenu] itemArray]) {
    if ([mi isSeparatorItem])
      continue;
    RDLTablixCommand *command = [self commandForMember:member axis:axis tablix:tab];
    BOOL on = NO;
    switch ((RDLTablixMenuTag)[mi tag]) {
    case RDLTablixMenuRepeatOnNewPage:
      command.settingKey = @"repeatOnNewPage";
      on = member.repeatOnNewPage;
      command.settingValue = @(!on);
      break;
    case RDLTablixMenuHideIfNoRows:
      command.settingKey = @"hideIfNoRows";
      on = member.hideIfNoRows;
      command.settingValue = @(!on);
      break;
    case RDLTablixMenuFixedData:
      command.settingKey = @"fixedData";
      on = member.fixedData;
      command.settingValue = @(!on);
      break;
    case RDLTablixMenuKeepWithNoGroup:
      command.settingKey = @"keepWithGroup";
      command.settingValue = @(RDLKeepWithGroupNone);
      on = keep == RDLKeepWithGroupNone || keep == RDLKeepWithGroupUnspecified;
      break;
    case RDLTablixMenuKeepWithGroupBefore:
      command.settingKey = @"keepWithGroup";
      command.settingValue = @(RDLKeepWithGroupBefore);
      on = keep == RDLKeepWithGroupBefore;
      break;
    case RDLTablixMenuKeepWithGroupAfter:
      command.settingKey = @"keepWithGroup";
      command.settingValue = @(RDLKeepWithGroupAfter);
      on = keep == RDLKeepWithGroupAfter;
      break;
    default:
      break;
    }
    [mi setState:on ? NSOnState : NSOffState];
    [mi setRepresentedObject:command];
  }
}

- (void)trimGroupMenuItem:(NSMenuItem *)item
                forMember:(RDLTablixMember *)member
                     axis:(RDLTablixAxis)axis
                   tablix:(RDLTablix *)tab {
  if (item == nil)
    return;
  if (member == nil) {
    [[item menu] removeItem:item];
    return;
  }
  NSMenu *sub = [item submenu];
  BOOL grouping = [member.groupExpressions count] > 0;
  if (!grouping) {
    RDLMenuRemoveItemWithTag(sub, RDLTablixMenuAddChildGroup);
    RDLMenuRemoveItemWithTag(sub, RDLTablixMenuAddTotalBefore);
    RDLMenuRemoveItemWithTag(sub, RDLTablixMenuAddTotalAfter);
  }
  if ([member.groupName length] == 0) {
    RDLMenuRemoveItemWithTag(sub, RDLTablixMenuDeleteGroup);
    RDLMenuRemoveItemWithTag(sub, RDLTablixMenuDeleteGroupAndLines);
    RDLMenuRemoveItemWithTag(sub, RDLTablixMenuGroupProperties);
  }
  RDLMenuTidySeparators(sub);
  NSArray<NSString *> *fields = [[_context.report dataSetNamed:tab.dataSetName] fieldNames] ?: @[];
  for (NSMenuItem *mi in [sub itemArray]) {
    if ([mi isSeparatorItem])
      continue;
    RDLTablixCommand *command = [self commandForMember:member axis:axis tablix:tab];
    switch ((RDLTablixMenuTag)[mi tag]) {
    case RDLTablixMenuAddParentGroup:
    case RDLTablixMenuAddChildGroup:
    case RDLTablixMenuAddGroupBefore:
    case RDLTablixMenuAddGroupAfter: {
      static const RDLGroupPlacement placements[] = {RDLGroupPlacementParent, RDLGroupPlacementChild,
                                                     RDLGroupPlacementBefore, RDLGroupPlacementAfter};
      command.placement = placements[[mi tag] - RDLTablixMenuAddParentGroup];
      [self fillPlacementMenu:[mi submenu] fields:fields command:command];
      continue;
    }
    case RDLTablixMenuAddTotalAfter:
      command.after = YES;
      break;
    case RDLTablixMenuDeleteGroupAndLines:
      command.withLines = YES;
      break;
    default:
      break;
    }
    [mi setRepresentedObject:command];
  }
}

// The template's "Expression…" stays last.
- (void)fillPlacementMenu:(NSMenu *)on fields:(NSArray<NSString *> *)fields command:(RDLTablixCommand *)command {
  NSMenuItem *asked = [on itemAtIndex:[on numberOfItems] - 1];
  NSArray<NSMenuItem *> *made = RDLMenuInsertCopies(asked, fields);
  [made enumerateObjectsUsingBlock:^(NSMenuItem *mi, NSUInteger i, BOOL *stop) {
    RDL_UNUSED(stop);
    RDLTablixCommand *onField = [command copy];
    onField.expression = [RDLValue sourceReadingField:fields[i]];
    [mi setRepresentedObject:onField];
  }];
  [asked setRepresentedObject:command];
}

- (RDLTablixCommand *)commandOfMenuItem:(NSMenuItem *)mi {
  id command = [mi representedObject];
  return [command isKindOfClass:[RDLTablixCommand class]] ? command : nil;
}

- (void)ctxSetMemberSetting:(NSMenuItem *)mi {
  RDLTablixCommand *command = [self commandOfMenuItem:mi];
  if (command.settingKey == nil)
    return;
  [_context.editor setValue:command.settingValue
                     forKey:command.settingKey
                   ofMember:command.member
                   ofTablix:command.tablix];
}

- (void)ctxAddGroup:(NSMenuItem *)mi {
  RDLTablixCommand *command = [self commandOfMenuItem:mi];
  if (command == nil)
    return;
  NSString *expression = command.expression;
  if (expression == nil)
    expression = [RDLExpressionEditor runForSource:@"" context:RDLExpressionContextText report:_context.report];
  if ([expression length] == 0)
    return;
  [_context.editor addGroupWithExpression:expression
                                placement:command.placement
                                 toMember:command.member
                                     axis:command.axis
                                 ofTablix:command.tablix];
}

- (void)ctxAddTotal:(NSMenuItem *)mi {
  RDLTablixCommand *command = [self commandOfMenuItem:mi];
  if (command != nil)
    [_context.editor addTotalBesideGroup:command.member after:command.after axis:command.axis ofTablix:command.tablix];
}

- (void)ctxDeleteGroup:(NSMenuItem *)mi {
  RDLTablixCommand *command = [self commandOfMenuItem:mi];
  if (command != nil)
    [_context.editor deleteGroup:command.member withLines:command.withLines axis:command.axis ofTablix:command.tablix];
}

- (void)ctxGroupProperties:(NSMenuItem *)mi {
  RDLTablixCommand *command = [self commandOfMenuItem:mi];
  if (command != nil)
    [RDLGroupPropertiesEditor runForGroup:command.member axis:command.axis ofTablix:command.tablix context:_context];
}

- (void)ctxInsertColumnBefore:(NSMenuItem *)mi {
  RDLTablixCommand *command = [self commandOfMenuItem:mi];
  [_context.editor insertTablixColumnAtIndex:command.column ofTablix:command.tablix];
}

- (void)ctxInsertColumnAfter:(NSMenuItem *)mi {
  RDLTablixCommand *command = [self commandOfMenuItem:mi];
  [_context.editor insertTablixColumnAtIndex:command.column + 1 ofTablix:command.tablix];
}

- (void)ctxDeleteColumn:(NSMenuItem *)mi {
  RDLTablixCommand *command = [self commandOfMenuItem:mi];
  [_context.editor removeTablixColumnAtIndex:command.column ofTablix:command.tablix];
}

- (void)ctxMergeRight:(NSMenuItem *)mi {
  RDLTablixCommand *command = [self commandOfMenuItem:mi];
  [_context.editor mergeTablixCellAtRow:command.cellRow
                                 column:command.cellColumn
                                  along:RDLTablixAxisColumns
                               ofTablix:command.tablix];
}

- (void)ctxMergeDown:(NSMenuItem *)mi {
  RDLTablixCommand *command = [self commandOfMenuItem:mi];
  [_context.editor mergeTablixCellAtRow:command.cellRow
                                 column:command.cellColumn
                                  along:RDLTablixAxisRows
                               ofTablix:command.tablix];
}

- (void)ctxSplitCell:(NSMenuItem *)mi {
  RDLTablixCommand *command = [self commandOfMenuItem:mi];
  [_context.editor splitTablixCellAtRow:command.cellRow column:command.cellColumn ofTablix:command.tablix];
}

- (void)ctxInsertRowAbove:(NSMenuItem *)mi {
  RDLTablixCommand *command = [self commandOfMenuItem:mi];
  [_context.editor insertTablixRowAtIndex:command.row ofTablix:command.tablix];
}

- (void)ctxInsertRowBelow:(NSMenuItem *)mi {
  RDLTablixCommand *command = [self commandOfMenuItem:mi];
  [_context.editor insertTablixRowAtIndex:command.row + 1 ofTablix:command.tablix];
}

- (void)ctxDeleteRow:(NSMenuItem *)mi {
  RDLTablixCommand *command = [self commandOfMenuItem:mi];
  [_context.editor removeTablixRowAtIndex:command.row ofTablix:command.tablix];
}

- (void)ctxToggleGrandTotal:(NSMenuItem *)mi {
  [_context.editor toggleGrandTotalOfTablix:[self commandOfMenuItem:mi].tablix];
}

- (void)ctxEditRichText:(NSMenuItem *)mi {
  RDL_UNUSED(mi);
  RDLItem *it = [_context selectedItem];
  if (it && [it isKindOfClass:[RDLTextbox class]])
    [RDLRichTextEditor runForTextbox:(RDLTextbox *)it context:_context];
}

// --- Hover tracking (tablix cell highlight + column-resize cursor) ----------

// GNUstep has no NSTrackingArea: tracking rect plus window-level mouse-moved events.
- (void)viewDidMoveToWindow {
  [[self window] setAcceptsMouseMovedEvents:YES];
  [self resetHoverTracking];
}

- (void)setFrameSize:(NSSize)size {
  [super setFrameSize:size];
  [self resetHoverTracking];
}

- (void)resetHoverTracking {
  if (_hoverTrackingTag) {
    [self removeTrackingRect:_hoverTrackingTag];
    _hoverTrackingTag = 0;
  }
  if ([self window])
    _hoverTrackingTag = [self addTrackingRect:[self bounds]
                                        owner:self
                                     userData:NULL
                                 assumeInside:NO];
}

@end
