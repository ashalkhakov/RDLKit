#import "RDLEditingContext.h"
#import "RDLPageGeometry.h"
#import "RDLDocument.h"
#import "RDLEditor.h"
#import "RDLItemFactory.h"
#import "RDLSelection.h"
#import "RDLSamples.h"

NSString * const RDLViewStateDidChangeNotification = @"RDLViewStateDidChangeNotification";

@implementation RDLEditingContext

- (instancetype)initWithDocument:(RDLDocument *)document {
  self = [super init];
  if (self) {
    _document = document ?: [[RDLDocument alloc] initWithReport:[RDLSamples blankReport]];
    _selection = [[RDLSelection alloc] init];
    _editor = [[RDLEditor alloc] initWithDocument:_document];
    _zoom = 1.0;
    _showsGrid = YES;
    // The document holds this weakly; the window controller owns its lifetime.
    _document.context = self;
    // Re-parsing source builds a new object graph, so the selection checks itself on whole-report changes.
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(documentDidChange:)
                                                 name:RDLDocumentDidChangeNotification
                                               object:_document];
  }
  return self;
}

- (void)dealloc {
  [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)documentDidChange:(NSNotification *)note {
  RDLChange *change = [note userInfo][RDLChangeKey];
  if (change.scope == RDLChangeScopeReport)
    [_selection validateAgainstReport:_document.report];
}

- (instancetype)initWithReport:(RDLReport *)report {
  return [self initWithDocument:[[RDLDocument alloc]
                                    initWithReport:report ?: [RDLSamples blankReport]]];
}

- (instancetype)init {
  return [self initWithReport:nil];
}

- (RDLReport *)report {
  return _document.report;
}

- (RDLItem *)selectedItem {
  return _selection.scope == RDLSelectionScopeItem ? _selection.item : nil;
}

#pragma mark - Loading

- (void)loadReport:(RDLReport *)report {
  if (report == nil)
    return;
  [_document loadReport:report];
  [_selection reset];
}

- (void)loadBlankReport {
  [self loadReport:[RDLSamples blankReport]];
}

- (void)loadSampleWithId:(NSString *)sampleId {
  RDLReport *report = [RDLSamples reportWithId:sampleId];
  if (report == nil)
    return;
  // So the sample's data documents and subreports are found beside it.
  [_document loadReport:report originURL:[RDLSamples URLForSampleWithId:sampleId]];
  [_selection reset];
}

// 400% because handle bands and group brackets scale with zoom; deep nesting needs zooming in.
const CGFloat RDLMinimumZoom = 0.4;
const CGFloat RDLMaximumZoom = 4.0;

- (RDLTablix *)engagedTablix {
  RDLSelection *selection = self.selection;
  if (selection.scope == RDLSelectionScopeTablixCell)
    return selection.tablix;
  if (selection.scope != RDLSelectionScopeItem || selection.item == nil)
    return nil;
  if ([selection.item isKindOfClass:[RDLTablix class]])
    return (RDLTablix *)selection.item;
  RDLTablix *owner = nil;
  if ([self.report cellContainingItem:selection.item tablix:&owner] != nil)
    return owner;
  for (RDLItem *item in [self.report allItemsIncludingNested]) {
    if (![item isKindOfClass:[RDLTablix class]])
      continue;
    RDLTablix *tablix = (RDLTablix *)item;
    for (RDLTablixRow *row in tablix.tablixBody.rows)
      for (RDLTablixCell *cell in row.cells)
        if ([cell.item.childItems containsObject:selection.item])
          return tablix;
  }
  return nil;
}

#pragma mark - View state

- (void)postViewStateChange {
  [[NSNotificationCenter defaultCenter]
      postNotificationName:RDLViewStateDidChangeNotification
                    object:self];
}

- (void)setZoom:(CGFloat)zoom {
  CGFloat clamped = MIN(RDLMaximumZoom, MAX(RDLMinimumZoom, zoom));
  if (clamped == _zoom)
    return;
  _zoom = clamped;
  [self postViewStateChange];
}

- (void)setShowsGrid:(BOOL)showsGrid {
  if (showsGrid == _showsGrid)
    return;
  _showsGrid = showsGrid;
  [self postViewStateChange];
}

NSArray<NSNumber *> *RDLZoomStops(void) {
  return @[ @0.4, @0.5, @0.75, @1.0, @1.25, @1.5, @2.0, @3.0, @4.0 ];
}

// A zoom near a stop counts as on it, so stepping moves to the next stop rather than to itself.
static const CGFloat kRDLZoomSame = 0.001;

- (void)zoomIn {
  for (NSNumber *stop in RDLZoomStops())
    if ([stop doubleValue] > _zoom + kRDLZoomSame) {
      self.zoom = [stop doubleValue];
      return;
    }
  self.zoom = RDLMaximumZoom;
}

- (void)zoomOut {
  for (NSNumber *stop in [RDLZoomStops() reverseObjectEnumerator])
    if ([stop doubleValue] < _zoom - kRDLZoomSame) {
      self.zoom = [stop doubleValue];
      return;
    }
  self.zoom = RDLMinimumZoom;
}

- (void)toggleGrid {
  self.showsGrid = !_showsGrid;
}

#pragma mark - Selection-driven operations

- (RDLInsertionPoint *)insertionPoint {
  return [RDLItemFactory insertionPointInReport:self.report selection:_selection];
}

- (NSArray<NSNumber *> *)allowedElementKinds {
  return [RDLItemFactory elementKindsAllowedAt:[self insertionPoint]];
}

- (NSString *)insertionDescription {
  return [[self insertionPoint] localizedDescription];
}

// An unbound data region gets an empty dataset of its own; one naming none would fall back to another region's.
- (void)giveDataSetTo:(RDLItem *)item {
  if (![item isKindOfClass:[RDLDataRegion class]])
    return;
  RDLDataRegion *region = (RDLDataRegion *)item;
  if ([region.dataSetName length] && [self.report dataSetNamed:region.dataSetName])
    return;
  NSString *base = [NSString stringWithFormat:@"%@Data", item.name ?: @"Region"];
  NSString *name = base;
  for (NSUInteger i = 2; [self.report dataSetNamed:name] != nil; i++)
    name = [NSString stringWithFormat:@"%@%lu", base, (unsigned long)i];
  RDLDataSet *dataSet = [[RDLDataSet alloc] init];
  dataSet.name = name;
  dataSet.dataSourceName = [[self.report.dataSources firstObject] name];
  dataSet.fields = @[];
  [_editor addDataSet:dataSet];
  region.dataSetName = name;
}

- (void)addItemOfKind:(RDLItemKind)kind {
  RDLInsertionPoint *point = [self insertionPoint];
  if (![RDLItemFactory kind:kind isAllowedAt:point])
    return;
  RDLItem *item = [RDLItemFactory itemOfKind:kind atPoint:point inReport:self.report];
  if (item == nil)
    return;
  [_editor beginGroup:[NSString stringWithFormat:@"Add %@", RDLTitleOfItemKind(kind)]];
  [self giveDataSetTo:item];
  if (point.cellTablix != nil) {
    [self addItem:item toCell:[self cellAtPoint:point] ofTablix:point.cellTablix bandKey:point.bandKey];
    [_editor endGroup];
    return;
  }
  NSUInteger index = [point.items count];
  if (point.sibling) {
    NSUInteger at = [point.items indexOfObjectIdenticalTo:point.sibling];
    if (at != NSNotFound)
      index = at + 1;
  }
  [_editor insertItem:item into:point.items bandKey:point.bandKey atIndex:index];
  [_editor endGroup];
  [_selection selectItem:item inBandWithKey:point.bandKey];
}

- (BOOL)moveSelectedItemInStacking:(RDLStackingMove)move {
  return [_editor moveItem:[self selectedItem] inStacking:move];
}

- (BOOL)canMoveSelectedItemInStacking:(RDLStackingMove)move {
  return [_editor canMoveItem:[self selectedItem] inStacking:move];
}

- (RDLInsertionPoint *)selectedEmptyCell {
  RDLInsertionPoint *point = [self insertionPoint];
  return point.cellTablix != nil && point.cell.item == nil ? point : nil;
}

// Makes the cell first for a corner the file wrote none for. Call inside the undo group of what goes in it.
- (RDLTablixCell *)cellAtPoint:(RDLInsertionPoint *)point {
  if (point.cell != nil || point.cornerRow < 0)
    return point.cell;
  return [_editor makeCornerCellAtRow:(NSUInteger)point.cornerRow
                               column:(NSUInteger)point.cornerColumn
                             ofTablix:point.cellTablix];
}

- (RDLTextbox *)blankTextboxForSelectedCell {
  RDLInsertionPoint *point = [self selectedEmptyCell];
  if (point == nil)
    return nil;
  RDLItem *item = [RDLItemFactory itemOfKind:RDLItemKindTextbox atPoint:point inReport:self.report];
  if (![item isKindOfClass:[RDLTextbox class]])
    return nil;
  // Blank: placeholder text is unwanted in a cell only being given a border.
  RDLTextbox *blank = (RDLTextbox *)item;
  blank.value = nil;
  return blank;
}

- (BOOL)addItemToSelectedEmptyCell:(RDLItem *)item {
  RDLInsertionPoint *point = [self selectedEmptyCell];
  if (point == nil || item == nil)
    return NO;
  [_editor beginGroup:nil];
  [self addItem:item toCell:[self cellAtPoint:point] ofTablix:point.cellTablix bandKey:point.bandKey];
  [_editor endGroup];
  return YES;
}

// A cell holds one item, so a second wraps both in a Rectangle, as Report Builder does.
- (void)addItem:(RDLItem *)item
         toCell:(RDLTablixCell *)cell
       ofTablix:(RDLTablix *)tablix
        bandKey:(NSString *)bandKey {
  RDLItem *existing = cell.item;
  if (existing == nil) {
    [_editor setItem:item inCell:cell ofTablix:tablix];
    [_selection selectItem:item inBandWithKey:bandKey];
    return;
  }
  RDLRectangle *box = [existing isKindOfClass:[RDLRectangle class]] ? (RDLRectangle *)existing : nil;
  [_editor beginGroup:@"Add to Cell"];
  if (box == nil) {
    // An item's own position means nothing in a cell but does inside a rectangle.
    box = [[RDLRectangle alloc] init];
    box.name = [self.report itemNameWithPrefix:@"Rectangle" besides:nil];
    box.width = existing.width > 0 ? existing.width : 1.6;
    box.height = existing.height > 0 ? existing.height : 0.28;
    existing.left = 0;
    existing.top = 0;
    [box.items addObject:existing];
    [_editor setItem:box inCell:cell ofTablix:tablix];
  }
  CGFloat top = 0;
  for (RDLItem *sibling in box.items)
    top = MAX(top, sibling.top + sibling.height);
  item.left = 0;
  item.top = top;
  [_editor addItem:item into:box.items bandKey:bandKey];
  [_editor endGroup];
  [_selection selectItem:item inBandWithKey:bandKey];
}

- (void)deleteSelectedItem {
  // Deleting is the only way to remove a page header or footer. The body can't be removed.
  if (_selection.scope == RDLSelectionScopeBand) {
    [_editor removePageSectionWithKey:_selection.bandKey];
    return;
  }
  NSArray<RDLItem *> *items = _selection.items;
  if ([items count] > 1) {
    [_editor beginGroup:@"Delete"];
    for (RDLItem *each in items)
      [self deleteItem:each];
    [_editor endGroup];
    return;
  }
  [self deleteItem:[self selectedItem]];
}

- (void)deleteItem:(RDLItem *)item {
  if (item == nil)
    return;
  // Deleting a cell's contents empties the cell.
  RDLTablix *tablix = nil;
  RDLTablixCell *cell = [self.report cellContainingItem:item tablix:&tablix];
  if (cell != nil) {
    NSInteger row = -1, column = -1;
    NSUInteger bodyRow = 0, bodyColumn = 0;
    if ([tablix getRow:&bodyRow column:&bodyColumn ofCell:cell]) {
      // Header rows and columns come before the body's in grid terms.
      row = (NSInteger)[RDLTablixGeometry gridRowOf:tablix forBodyRow:bodyRow];
      column = (NSInteger)[RDLTablixGeometry gridColumnOf:tablix forBodyColumn:bodyColumn];
    } else if ([tablix getCornerRow:&bodyRow column:&bodyColumn ofCell:cell]) {
      row = (NSInteger)bodyRow;
      column = (NSInteger)bodyColumn;
    }
    [_editor setItem:nil inCell:cell ofTablix:tablix];
    [_selection selectCellOfTablix:tablix row:row column:column inBandWithKey:_selection.bandKey];
    return;
  }
  NSString *bandKey = nil;
  [_editor containerOfItem:item bandKey:&bandKey];
  if ([_editor removeItem:item])
    [_selection selectBandWithKey:bandKey ?: _selection.bandKey];
}

#pragma mark - Item clipboard

static NSString * const kRDLItemPboardType = @"com.rdlkit.item-xml";

- (BOOL)copySelectedItem {
  NSString *xml = [RDLEditor XMLStringForItem:[self selectedItem]];
  if (xml == nil)
    return NO;
  NSPasteboard *pb = [NSPasteboard generalPasteboard];
  [pb declareTypes:@[ kRDLItemPboardType, NSStringPboardType ] owner:nil];
  [pb setString:xml forType:kRDLItemPboardType];
  [pb setString:xml forType:NSStringPboardType];
  return YES;
}

- (void)cutSelectedItem {
  if ([self copySelectedItem])
    [self deleteSelectedItem];
}

- (BOOL)canPaste {
  return [[NSPasteboard generalPasteboard] stringForType:kRDLItemPboardType] != nil;
}

- (void)pasteItem {
  NSString *xml = [[NSPasteboard generalPasteboard] stringForType:kRDLItemPboardType];
  [self insertCopiedItem:[RDLEditor itemFromXMLString:xml]];
}

- (void)duplicateSelectedItem {
  NSString *xml = [RDLEditor XMLStringForItem:[self selectedItem]];
  [self insertCopiedItem:[RDLEditor itemFromXMLString:xml]];
}

- (void)insertCopiedItem:(RDLItem *)item {
  if (item == nil)
    return;
  RDLInsertionPoint *point = [self insertionPoint];
  [self.report renameItemTreeApart:item];
  // A cell places its item, so there is nothing to offset.
  if (point.cellTablix != nil) {
    [_editor beginGroup:@"Paste"];
    [_editor setItem:item inCell:[self cellAtPoint:point] ofTablix:point.cellTablix];
    [_editor endGroup];
    [_selection selectItem:item inBandWithKey:point.bandKey];
    return;
  }
  CGFloat step = [RDLEditor gridStep] * 2;
  item.left = [RDLEditor snap:item.left + step];
  item.top = [RDLEditor snap:item.top + step];
  [_editor beginGroup:@"Paste"];
  [_editor insertItem:item into:point.items bandKey:point.bandKey atIndex:[point.items count]];
  [_editor endGroup];
  [_selection selectItem:item inBandWithKey:point.bandKey];
}

@end