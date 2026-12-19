#import "RDLOutlineDataSource.h"
#import "RDLItemFactory.h"
#import "RDLSelection.h"
#import "RDLEditingContext.h"
#import "RDLCompatibility.h"

typedef NS_ENUM(NSInteger, RDLNodeKind) {
  RDLNodeReport = 0,
  RDLNodeBand,
  RDLNodeItem,
  // The tablix grid: a node per TablixBody row and, under it, per cell.
  RDLNodeTablixRow,
  RDLNodeTablixCell
};

@interface RDLOutlineNode : NSObject
@property (nonatomic, assign) RDLNodeKind kind;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *bandKey;
@property (nonatomic, strong) RDLItem *item;
// -1 outside row and cell nodes.
@property (nonatomic, strong) RDLTablix *tablix;
@property (nonatomic, assign) NSInteger row;
@property (nonatomic, assign) NSInteger column;
@property (nonatomic, strong) NSMutableArray<RDLOutlineNode *> *children;
@end

@implementation RDLOutlineNode
- (instancetype)init {
  self = [super init];
  if (self) {
    _children = [NSMutableArray array];
    _row = -1;
    _column = -1;
  }
  return self;
}
@end


// NSOutlineView remembers expansion and selection by item identity, so nodes are reused across rebuilds.
static id RDLNodeKeyForItem(RDLItem *item) {
  return [NSValue valueWithPointer:(__bridge const void *)item];
}

static NSString *const RDLOutlineDragType = @"RDLOutlineRow";

@implementation RDLOutlineDataSource {
  NSOutlineView *_outlineView;
  // The pasteboard carries only a mark.
  NSArray<RDLOutlineNode *> *_draggedNodes;
  RDLEditingContext *_ctx;
  RDLOutlineNode *_rootNode;
  NSMutableDictionary *_nodesByKey;
  NSMutableDictionary *_previousNodesByKey;
  // -selectRowIndexes: calls back into -outlineViewSelectionDidChange:, which would re-post the selection.
  BOOL _reloading;
}

- (instancetype)initWithOutlineView:(NSOutlineView *)outlineView
                            context:(RDLEditingContext *)context {
  self = [super init];
  if (self) {
    _outlineView = outlineView;
    [outlineView registerForDraggedTypes:@[ RDLOutlineDragType ]];
    // Without it a table drags under a "cannot drop" badge.
    [outlineView setDraggingSourceOperationMask:NSDragOperationMove forLocal:YES];
    [outlineView setDraggingSourceOperationMask:NSDragOperationNone forLocal:NO];
    _ctx = context;
    _nodesByKey = [NSMutableDictionary dictionary];
    [outlineView setDataSource:self];
    [outlineView setDelegate:self];
    [self reload];
  }
  return self;
}

- (void)reload {
  if (_reloading)
    return;
  _reloading = YES;
  [self rebuildTree];
  [_outlineView reloadData];
  [self expandAllFrom:_rootNode];
  [self selectRowForSelection];
  _reloading = NO;
}

- (void)syncSelection {
  if (_reloading)
    return;
  _reloading = YES;
  [self selectRowForSelection];
  _reloading = NO;
}

- (void)selectRowForSelection {
  RDLOutlineNode *node = [self findSelectedNodeIn:_rootNode];
  if (node == nil) {
    [_outlineView deselectAll:nil];
    return;
  }
  NSInteger row = [_outlineView rowForItem:node];
  if (row >= 0)
    [_outlineView selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row]
              byExtendingSelection:NO];
}

- (RDLOutlineNode *)nodeForKey:(id)key kind:(RDLNodeKind)kind {
  RDLOutlineNode *node = _previousNodesByKey[key];
  if (node == nil)
    node = [[RDLOutlineNode alloc] init];
  node.kind = kind;
  [node.children removeAllObjects];
  _nodesByKey[key] = node;
  return node;
}

- (void)addNodesForItems:(NSArray *)items to:(RDLOutlineNode *)parent bandKey:(NSString *)key {
  for (RDLItem *it in items) {
    RDLOutlineNode *n = [self nodeForKey:RDLNodeKeyForItem(it) kind:RDLNodeItem];
    n.title = [NSString stringWithFormat:@"%@  %@", it.rdlElementName, it.name ?: @""];
    n.bandKey = key;
    n.item = it;
    [parent.children addObject:n];
    if ([it.childItems count])
      [self addNodesForItems:it.childItems to:n bandKey:key];
    if ([it isKindOfClass:[RDLTablix class]])
      [self addNodesForGridOf:(RDLTablix *)it to:n bandKey:key];
  }
}

// Empty cells are nodes too: the outline is how to find one not visible on the canvas.
- (void)addNodesForGridOf:(RDLTablix *)tablix
                       to:(RDLOutlineNode *)parent
                  bandKey:(NSString *)key {
  NSArray<RDLTablixRow *> *rows = tablix.tablixBody.rows;
  for (NSUInteger r = 0; r < [rows count]; r++) {
    NSString *rowKey = [NSString stringWithFormat:@"row:%p:%lu", (void *)tablix, (unsigned long)r];
    RDLOutlineNode *rowNode = [self nodeForKey:rowKey kind:RDLNodeTablixRow];
    rowNode.title = [NSString stringWithFormat:@"Row %lu", (unsigned long)r + 1];
    rowNode.bandKey = key;
    rowNode.item = tablix;
    rowNode.tablix = tablix;
    rowNode.row = (NSInteger)r;
    [parent.children addObject:rowNode];

    NSArray<RDLTablixCell *> *cells = rows[r].cells;
    for (NSUInteger c = 0; c < [cells count]; c++) {
      NSString *cellKey =
          [NSString stringWithFormat:@"cell:%p:%lu:%lu", (void *)tablix, (unsigned long)r,
                                     (unsigned long)c];
      RDLOutlineNode *cellNode = [self nodeForKey:cellKey kind:RDLNodeTablixCell];
      RDLItem *content = cells[c].item;
      cellNode.title = content != nil
                           ? [NSString stringWithFormat:@"Column %lu  ·  %@  %@",
                                                        (unsigned long)c + 1,
                                                        content.rdlElementName, content.name ?: @""]
                           : [NSString stringWithFormat:@"Column %lu  ·  empty",
                                                        (unsigned long)c + 1];
      cellNode.bandKey = key;
      cellNode.item = content;
      cellNode.tablix = tablix;
      cellNode.row = (NSInteger)r;
      cellNode.column = (NSInteger)c;
      [rowNode.children addObject:cellNode];
      if ([content.childItems count])
        [self addNodesForItems:content.childItems to:cellNode bandKey:key];
    }
  }
}

- (void)rebuildTree {
  RDLReport *report = _ctx.report;
  _previousNodesByKey = _nodesByKey;
  _nodesByKey = [NSMutableDictionary dictionary];
  RDLOutlineNode *root = [self nodeForKey:@"report" kind:RDLNodeReport];
  root.title = report.name ?: @"Report";
  for (NSString *key in [RDLReport bandKeys]) {
    RDLOutlineNode *bn = [self nodeForKey:[@"band:" stringByAppendingString:key]
                                     kind:RDLNodeBand];
    bn.title = [RDLItemFactory titleForBandKey:key];
    bn.bandKey = key;
    [root.children addObject:bn];
    [self addNodesForItems:[report bandWithKey:key].items to:bn bandKey:key];
  }
  _rootNode = root;
  _previousNodesByKey = nil;
}

- (RDLOutlineNode *)findSelectedNodeIn:(RDLOutlineNode *)node {
  RDLSelection *sel = _ctx.selection;
  if (sel.scope == RDLSelectionScopeReport && node.kind == RDLNodeReport)
    return node;
  if (sel.scope == RDLSelectionScopeBand && node.kind == RDLNodeBand &&
      [node.bandKey isEqualToString:sel.bandKey])
    return node;
  if (sel.scope == RDLSelectionScopeItem && node.kind == RDLNodeItem &&
      node.item == sel.item)
    return node;
  if (sel.scope == RDLSelectionScopeItem && node.kind == RDLNodeTablixCell &&
      node.item != nil && node.item == sel.item)
    return node;
  if (sel.scope == RDLSelectionScopeTablixCell && node.kind == RDLNodeTablixCell &&
      node.tablix == sel.tablix && node.row == sel.cellRow && node.column == sel.cellColumn)
    return node;
  for (RDLOutlineNode *child in node.children) {
    RDLOutlineNode *f = [self findSelectedNodeIn:child];
    if (f)
      return f;
  }
  return nil;
}

- (void)expandAllFrom:(RDLOutlineNode *)node {
  [_outlineView expandItem:node];
  for (RDLOutlineNode *child in node.children)
    [self expandAllFrom:child];
}

#pragma mark - Dragging

// nil for a tablix grid, arranged by the canvas and the tablix panel, not by dragging rows.
- (NSMutableArray *)itemListOfNode:(RDLOutlineNode *)node bandKey:(NSString **)outBandKey {
  if (node == nil || node.kind == RDLNodeReport)
    return nil;
  if (outBandKey)
    *outBandKey = node.bandKey;
  if (node.kind == RDLNodeBand)
    return [_ctx.report bandWithKey:node.bandKey].items;
  if (node.kind == RDLNodeItem && [node.item isKindOfClass:[RDLRectangle class]])
    return [(RDLRectangle *)node.item items];
  return nil;
}

- (BOOL)outlineView:(NSOutlineView *)outline
         writeItems:(NSArray *)items
       toPasteboard:(NSPasteboard *)pasteboard {
  RDL_UNUSED(outline);
  NSMutableArray<RDLOutlineNode *> *nodes = [NSMutableArray array];
  for (RDLOutlineNode *node in items)
    if (node.kind == RDLNodeItem && node.item != nil)
      [nodes addObject:node];
  if ([nodes count] == 0)
    return NO;
  _draggedNodes = nodes;
  // No owner: on GNUstep the pasteboard server would call back, which a Windows client could miss.
  [pasteboard declareTypes:@[ RDLOutlineDragType ] owner:nil];
  [pasteboard setString:@"row" forType:RDLOutlineDragType];
  return YES;
}

- (NSDragOperation)outlineView:(NSOutlineView *)outline
                  validateDrop:(id<NSDraggingInfo>)info
                  proposedItem:(id)item
            proposedChildIndex:(NSInteger)index {
  RDL_UNUSED(outline);
  RDL_UNUSED(info);
  // Onto a row would put the item inside it, which only rectangles and bands take.
  if (index == NSOutlineViewDropOnItemIndex)
    return NSDragOperationNone;
  NSMutableArray *into = [self itemListOfNode:item bandKey:NULL];
  if (into == nil || [_draggedNodes count] == 0)
    return NSDragOperationNone;
  for (RDLOutlineNode *node in _draggedNodes)
    if ([node.item isKindOfClass:[RDLRectangle class]] && into == [(RDLRectangle *)node.item items])
      return NSDragOperationNone;
  return NSDragOperationMove;
}

- (BOOL)outlineView:(NSOutlineView *)outline
         acceptDrop:(id<NSDraggingInfo>)info
               item:(id)item
         childIndex:(NSInteger)index {
  RDL_UNUSED(outline);
  RDL_UNUSED(info);
  NSString *bandKey = nil;
  NSMutableArray *into = [self itemListOfNode:item bandKey:&bandKey];
  if (into == nil || [_draggedNodes count] == 0)
    return NO;
  NSUInteger at = index < 0 ? [into count] : (NSUInteger)index;
  BOOL moved = NO;
  [_ctx.editor beginGroup:@"Move"];
  for (RDLOutlineNode *node in _draggedNodes) {
    if ([_ctx.editor moveItem:node.item into:into bandKey:bandKey atIndex:at])
      moved = YES;
    // Each after the last, so several dragged together keep their order.
    at = MIN([into indexOfObjectIdenticalTo:node.item] + 1, [into count]);
  }
  [_ctx.editor endGroup];
  _draggedNodes = nil;
  [self reload];
  return moved;
}

#pragma mark - NSOutlineViewDataSource

- (NSInteger)outlineView:(NSOutlineView *)outline numberOfChildrenOfItem:(id)item {
  (void)outline;
  if (item == nil)
    return _rootNode ? 1 : 0;
  return (NSInteger)[((RDLOutlineNode *)item).children count];
}

- (id)outlineView:(NSOutlineView *)outline child:(NSInteger)index ofItem:(id)item {
  (void)outline;
  if (item == nil)
    return _rootNode;
  return ((RDLOutlineNode *)item).children[(NSUInteger)index];
}

- (BOOL)outlineView:(NSOutlineView *)outline isItemExpandable:(id)item {
  (void)outline;
  return [((RDLOutlineNode *)item).children count] > 0;
}

- (id)outlineView:(NSOutlineView *)outline
    objectValueForTableColumn:(NSTableColumn *)column
                       byItem:(id)item {
  (void)outline;
  (void)column;
  return ((RDLOutlineNode *)item).title ?: @"";
}

- (void)outlineView:(NSOutlineView *)outline
    willDisplayCell:(id)cell
     forTableColumn:(NSTableColumn *)column
               item:(id)item {
  (void)outline;
  (void)column;
  RDLOutlineNode *node = item;
  if ([cell isKindOfClass:[NSTextFieldCell class]]) {
    BOOL structural = node.kind != RDLNodeItem &&
                      !(node.kind == RDLNodeTablixCell && node.item != nil);
    [cell setFont:structural ? [NSFont boldSystemFontOfSize:11] : [NSFont systemFontOfSize:11]];
  }
}

#pragma mark - NSOutlineViewDelegate

- (void)outlineViewSelectionDidChange:(NSNotification *)notification {
  (void)notification;
  if (_reloading)
    return;
  NSInteger row = [_outlineView selectedRow];
  if (row < 0)
    return;
  RDLOutlineNode *node = [_outlineView itemAtRow:row];
  RDLSelection *sel = _ctx.selection;
  if (node.kind == RDLNodeReport)
    [sel selectReport];
  else if (node.kind == RDLNodeBand)
    [sel selectBandWithKey:node.bandKey];
  else if (node.kind == RDLNodeTablixCell && node.item == nil)
    // The node counts in the body; a selection counts in the grid, which has heading rows and header columns first.
    [sel selectCellOfTablix:node.tablix
                        row:(NSInteger)[RDLTablixGeometry gridRowOf:node.tablix forBodyRow:(NSUInteger)node.row]
                     column:(NSInteger)[RDLTablixGeometry gridColumnOf:node.tablix
                                                         forBodyColumn:(NSUInteger)node.column]
              inBandWithKey:node.bandKey];
  else
    [sel selectItem:node.item inBandWithKey:node.bandKey];
}

@end
