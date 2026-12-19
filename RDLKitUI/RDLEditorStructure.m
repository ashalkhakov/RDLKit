/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLEditorInternal.h"

#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"

@implementation RDLEditor (RDLStructure)

#pragma mark - Structure

- (NSMutableArray *)containerOfItem:(RDLItem *)item bandKey:(NSString **)outBandKey {
  if (outBandKey)
    *outBandKey = nil;
  if (item == nil)
    return nil;
  for (NSString *k in [RDLReport bandKeys]) {
    RDLBand *band = [self.document.report bandWithKey:k];
    NSMutableArray *found = RDLContainerIn(band.items, item);
    if (found) {
      if (outBandKey)
        *outBandKey = k;
      return found;
    }
  }
  return nil;
}

- (void)insertItem:(RDLItem *)item
              into:(NSMutableArray *)container
           bandKey:(NSString *)bandKey
           atIndex:(NSUInteger)index {
  if (item == nil || container == nil)
    return;
  NSUInteger i = MIN(index, [container count]);
  [self beginGroup:@"Add Element"];
  [[self undoProxy] removeItem:item];
  [container insertObject:item atIndex:i];
  [self endGroup];
  [self noteChange:[RDLChange structureChange:item bandKey:bandKey]];
}

- (void)addItem:(RDLItem *)item into:(NSMutableArray *)container bandKey:(NSString *)bandKey {
  [self insertItem:item into:container bandKey:bandKey atIndex:[container count]];
}

// Dropping a rectangle into itself or its contents would take it out of the report.
static BOOL RDLContainerIsWithin(NSMutableArray *container, RDLItem *item) {
  if (item.childItems == container)
    return YES;
  for (RDLItem *child in item.childItems)
    if (RDLContainerIsWithin(container, child))
      return YES;
  return NO;
}

- (BOOL)moveItem:(RDLItem *)item
            into:(NSMutableArray *)container
         bandKey:(NSString *)bandKey
         atIndex:(NSUInteger)index {
  NSString *wasBand = nil;
  NSMutableArray *from = [self containerOfItem:item bandKey:&wasBand];
  if (item == nil || container == nil || from == nil || RDLContainerIsWithin(container, item))
    return NO;
  NSUInteger was = [from indexOfObjectIdenticalTo:item];
  NSUInteger to = MIN(index, [container count]);
  if (from == container && (to == was || to == was + 1))
    return NO;
  [self beginGroup:@"Move"];
  [[self undoProxy] moveItem:item into:from bandKey:wasBand atIndex:was];
  [from removeObjectAtIndex:was];
  if (from == container && to > was)
    to -= 1;
  [container insertObject:item atIndex:MIN(to, [container count])];
  [self endGroup];
  [self noteChange:[RDLChange structureChange:nil bandKey:bandKey ?: wasBand]];
  return YES;
}

- (BOOL)removeItem:(RDLItem *)item {
  NSString *bandKey = nil;
  NSMutableArray *container = [self containerOfItem:item bandKey:&bandKey];
  if (container == nil)
    return NO;
  NSUInteger index = [container indexOfObjectIdenticalTo:item];
  if (index == NSNotFound)
    return NO;
  [self beginGroup:@"Delete"];
  [[self undoProxy] insertItem:item into:container bandKey:bandKey atIndex:index];
  [container removeObjectAtIndex:index];
  [self endGroup];
  [self noteChange:[RDLChange structureChange:nil bandKey:bandKey]];
  return YES;
}

#pragma mark - Tablix

- (void)setItem:(RDLItem *)item inCell:(RDLTablixCell *)cell ofTablix:(RDLTablix *)tablix {
  if (cell == nil || ![tablix isKindOfClass:[RDLTablix class]] || cell.item == item)
    return;
  // By position: undo puts back copies of the cells, so the cell object is gone by then.
  NSUInteger row = 0, column = 0;
  BOOL corner = NO;
  if (![tablix getRow:&row column:&column ofCell:cell]) {
    corner = YES;
    if (![tablix getCornerRow:&row column:&column ofCell:cell])
      return;
  }
  RDLItem *old = cell.item;
  [self beginGroup:item ? @"Put in Cell" : @"Empty Cell"];
  [[self undoProxy] setItem:old inCellAtRow:row column:column corner:corner ofTablix:tablix];
  cell.item = item;
  [self.document.report adoptItems];
  [self endGroup];
  [self noteChange:[RDLChange structureChange:tablix bandKey:nil]];
}

// In inches.
static const CGFloat kRDLInsertedColumnWidth = 1.2;
static NSString * const kRDLStructureToken = @"structure";

// Snapshot as XML for undo, one per open group, so a column drag undoes in one step.
- (BOOL)changeStructureOfTablix:(RDLTablix *)tablix action:(NSString *)action change:(BOOL (^)(void))change {
  if (![tablix isKindOfClass:[RDLTablix class]])
    return NO;
  NSString *before = [self hasRegisteredInverseFor:tablix token:kRDLStructureToken]
                         ? nil
                         : [RDLEditor XMLStringForItem:tablix];
  if (!change())
    return NO;
  [self beginGroup:action];
  if (before != nil && [self shouldRegisterInverseFor:tablix token:kRDLStructureToken])
    [[self undoProxy] restoreStructureOfTablix:tablix fromXML:before];
  [self endGroup];
  [self.document.report adoptItems];
  [self noteChange:[RDLChange structureChange:tablix bandKey:nil]];
  return YES;
}

- (void)setItem:(RDLItem *)item
    inCellAtRow:(NSUInteger)row
         column:(NSUInteger)column
         corner:(BOOL)corner
       ofTablix:(RDLTablix *)tablix {
  NSArray *cells = corner ? (row < [tablix.cornerRows count] ? tablix.cornerRows[row] : nil)
                          : (row < [tablix.tablixBody.rows count] ? tablix.tablixBody.rows[row].cells : nil);
  [self setItem:item inCell:column < [cells count] ? cells[column] : nil ofTablix:tablix];
}

- (RDLTablixCell *)makeCornerCellAtRow:(NSUInteger)row column:(NSUInteger)column ofTablix:(RDLTablix *)tablix {
  NSArray *written = row < [tablix.cornerRows count] ? tablix.cornerRows[row] : nil;
  if (column < [written count])
    return written[column];
  __block RDLTablixCell *cell = nil;
  [self changeStructureOfTablix:tablix
                         action:@"Add Corner"
                         change:^BOOL {
                           cell = [RDLTablixStructure makeCornerCellAtRow:row column:column inTablix:tablix];
                           return cell != nil;
                         }];
  return cell;
}

// Into the same object, so references to it stay valid.
static void RDLTransplantTablix(RDLTablix *into, RDLTablix *from) {
  into.tablixBody = from.tablixBody;
  into.rowHierarchy = from.rowHierarchy;
  into.columnHierarchy = from.columnHierarchy;
  into.cornerRows = from.cornerRows;
  into.width = from.width;
  into.height = from.height;
  into.dataSetName = from.dataSetName;
  into.filters = from.filters;
}

// Each slot answers -item and -setItem:.
static void RDLCollectHeaderSlots(NSArray<RDLTablixMember *> *members, NSMutableArray *slots) {
  for (RDLTablixMember *member in members) {
    if (member.header != nil)
      [slots addObject:member.header];
    RDLCollectHeaderSlots(member.members, slots);
  }
}

static NSArray *RDLItemSlotsOfTablix(RDLTablix *tablix) {
  NSMutableArray *slots = [NSMutableArray array];
  for (RDLTablixRow *row in tablix.tablixBody.rows)
    [slots addObjectsFromArray:row.cells];
  for (NSArray *row in tablix.cornerRows)
    [slots addObjectsFromArray:row];
  RDLCollectHeaderSlots(tablix.rowHierarchy.members, slots);
  RDLCollectHeaderSlots(tablix.columnHierarchy.members, slots);
  return slots;
}

#pragma mark - Charts

// Into the same object, so references to it stay valid.
static void RDLTransplantChart(RDLChart *into, RDLChart *from) {
  into.series = from.series;
  into.categoryMembers = from.categoryMembers;
  into.seriesMembers = from.seriesMembers;
  into.categoryAxis = from.categoryAxis;
  into.valueAxis = from.valueAxis;
  into.secondaryValueAxes = from.secondaryValueAxes;
  into.customPaletteColors = from.customPaletteColors;
}

- (BOOL)changeChart:(RDLChart *)chart action:(NSString *)action change:(void (^)(void))change {
  if (![chart isKindOfClass:[RDLChart class]])
    return NO;
  NSString *before = [RDLEditor XMLStringForItem:chart];
  change();
  if ([[RDLEditor XMLStringForItem:chart] isEqualToString:before])
    return NO;
  [self beginGroup:action];
  [[self undoProxy] restoreChart:chart fromXML:before];
  [self endGroup];
  [self noteChange:[RDLChange structureChange:chart bandKey:nil]];
  return YES;
}

- (void)restoreChart:(RDLChart *)chart fromXML:(NSString *)xml {
  RDLChart *saved = (RDLChart *)[RDLEditor itemFromXMLString:xml];
  if (![saved isKindOfClass:[RDLChart class]])
    return;
  [self beginGroup:nil];
  [[self undoProxy] restoreChart:chart fromXML:[RDLEditor XMLStringForItem:chart]];
  RDLTransplantChart(chart, saved);
  [self endGroup];
  [self noteChange:[RDLChange structureChange:chart bandKey:nil]];
}

- (BOOL)setSeriesOfChart:(RDLChart *)chart from:(RDLChart *)edited {
  if (![edited isKindOfClass:[RDLChart class]])
    return NO;
  return [self changeChart:chart
                    action:@"Series Properties"
                    change:^{
                      chart.series = edited.series;
                    }];
}

- (BOOL)setAxesOfChart:(RDLChart *)chart from:(RDLChart *)edited {
  if (![edited isKindOfClass:[RDLChart class]])
    return NO;
  return [self changeChart:chart
                    action:@"Axis Properties"
                    change:^{
                      chart.categoryAxis = edited.categoryAxis;
                      chart.valueAxis = edited.valueAxis;
                      chart.secondaryValueAxes = edited.secondaryValueAxes;
                    }];
}

- (void)restoreStructureOfTablix:(RDLTablix *)tablix fromXML:(NSString *)xml {
  RDLTablix *saved = (RDLTablix *)[RDLEditor itemFromXMLString:xml];
  if (![saved isKindOfClass:[RDLTablix class]] || ![tablix isKindOfClass:[RDLTablix class]])
    return;
  [self beginGroup:nil];
  [[self undoProxy] restoreStructureOfTablix:tablix fromXML:[RDLEditor XMLStringForItem:tablix]];
  // By name, the report's key for an item.
  if (_retiredItems == nil)
    _retiredItems = [NSMutableDictionary dictionary];
  NSMutableDictionary<NSString *, RDLItem *> *live = [_retiredItems mutableCopy];
  for (id slot in RDLItemSlotsOfTablix(tablix)) {
    RDLItem *item = [slot valueForKey:@"item"];
    if ([item.name length])
      live[item.name] = item;
  }
  RDLTransplantTablix(tablix, saved);
  // The snapshot's cells hold copies; swap each for the original object, which the undo steps reference.
  for (id slot in RDLItemSlotsOfTablix(tablix)) {
    RDLItem *copy = [slot valueForKey:@"item"];
    RDLItem *original = [copy.name length] ? live[copy.name] : nil;
    if (original != nil && [original class] == [copy class]) {
      [slot setValue:original forKey:@"item"];
      [live removeObjectForKey:copy.name];
    }
  }
  [_retiredItems setDictionary:live];
  [self.document.report adoptItems];
  [self endGroup];
  [self noteChange:[RDLChange structureChange:tablix bandKey:nil]];
}

// Exactly as given: the canvas snaps a dragged width before it gets here.
- (void)setTablixColumn:(NSUInteger)index width:(CGFloat)width ofTablix:(RDLTablix *)tablix {
  [self changeStructureOfTablix:tablix
                         action:@"Resize Column"
                         change:^BOOL {
                           return [RDLTablixStructure setWidth:width ofColumn:index inTablix:tablix];
                         }];
}

- (void)setTablixRow:(NSUInteger)index height:(CGFloat)height ofTablix:(RDLTablix *)tablix {
  [self changeStructureOfTablix:tablix
                         action:@"Resize Row"
                         change:^BOOL {
                           return [RDLTablixStructure setHeight:height ofRow:index inTablix:tablix];
                         }];
}

- (void)insertTablixColumnAtIndex:(NSUInteger)index ofTablix:(RDLTablix *)tablix {
  RDLReport *report = self.document.report;
  [self changeStructureOfTablix:tablix
                         action:@"Insert Column"
                         change:^BOOL {
                           return [RDLTablixStructure insertColumnAtIndex:index
                                                                    width:kRDLInsertedColumnWidth
                                                                 inTablix:tablix
                                                                   report:report];
                         }];
}

- (BOOL)insertTablixRowAtIndex:(NSUInteger)index ofTablix:(RDLTablix *)tablix {
  RDLReport *report = self.document.report;
  NSArray<RDLTablixRow *> *rows = tablix.tablixBody.rows;
  if ([rows count] == 0)
    return NO;
  CGFloat height = rows[MIN(index, [rows count] - 1)].height;
  return [self changeStructureOfTablix:tablix
                                action:@"Insert Row"
                                change:^BOOL {
                                  return [RDLTablixStructure insertRowAtIndex:index
                                                                       height:height
                                                                     inTablix:tablix
                                                                       report:report];
                                }];
}

- (BOOL)removeTablixRowAtIndex:(NSUInteger)index ofTablix:(RDLTablix *)tablix {
  return [self changeStructureOfTablix:tablix
                                action:@"Delete Row"
                                change:^BOOL {
                                  return [RDLTablixStructure removeRowAtIndex:index inTablix:tablix];
                                }];
}

- (BOOL)setValue:(id)value forKey:(NSString *)key ofMember:(RDLTablixMember *)member ofTablix:(RDLTablix *)tablix {
  if (member == nil || [key length] == 0 ||
      ([tablix.rowHierarchy pathToMember:member] == nil && [tablix.columnHierarchy pathToMember:member] == nil))
    return NO;
  return [self changeStructureOfTablix:tablix
                                action:@"Row Settings"
                                change:^BOOL {
                                  if (RDLValuesEqual([member valueForKey:key], value))
                                    return NO;
                                  [member setValue:value forKey:key];
                                  return YES;
                                }];
}

- (BOOL)mergeTablixCellAtRow:(NSUInteger)row
                      column:(NSUInteger)column
                       along:(RDLTablixAxis)axis
                    ofTablix:(RDLTablix *)tablix {
  return [self changeStructureOfTablix:tablix
                                action:@"Merge Cells"
                                change:^BOOL {
                                  return [RDLTablixStructure mergeCellAtRow:row
                                                                     column:column
                                                                      along:axis
                                                                   inTablix:tablix
                                                                      apply:YES];
                                }];
}

- (BOOL)splitTablixCellAtRow:(NSUInteger)row column:(NSUInteger)column ofTablix:(RDLTablix *)tablix {
  RDLReport *report = self.document.report;
  return [self changeStructureOfTablix:tablix
                                action:@"Split Cell"
                                change:^BOOL {
                                  return [RDLTablixStructure splitCellAtRow:row
                                                                     column:column
                                                                   inTablix:tablix
                                                                     report:report];
                                }];
}

- (void)moveTablixColumnAtIndex:(NSUInteger)from
                        toIndex:(NSUInteger)to
                       ofTablix:(RDLTablix *)tablix {
  [self changeStructureOfTablix:tablix
                         action:@"Move Column"
                         change:^BOOL {
                           return [RDLTablixStructure moveColumnAtIndex:from toIndex:to inTablix:tablix];
                         }];
}

- (void)removeTablixColumnAtIndex:(NSUInteger)index ofTablix:(RDLTablix *)tablix {
  [self changeStructureOfTablix:tablix
                         action:@"Delete Column"
                         change:^BOOL {
                           return [RDLTablixStructure removeColumnAtIndex:index inTablix:tablix];
                         }];
}

- (void)toggleGrandTotalOfTablix:(RDLTablix *)tablix {
  RDLReport *report = self.document.report;
  [self changeStructureOfTablix:tablix
                         action:@"Grand Total"
                         change:^BOOL {
                           return [RDLTablixStructure tablixHasTotalRow:tablix]
                                      ? [RDLTablixStructure removeTotalRowFromTablix:tablix]
                                      : [RDLTablixStructure addTotalRowToTablix:tablix report:report];
                         }];
}

- (RDLTablixMember *)addGroupWithExpression:(NSString *)expression
                                  placement:(RDLGroupPlacement)placement
                                   toMember:(RDLTablixMember *)member
                                       axis:(RDLTablixAxis)axis
                                   ofTablix:(RDLTablix *)tablix {
  RDLReport *report = self.document.report;
  __block RDLTablixMember *added = nil;
  [self changeStructureOfTablix:tablix
                         action:@"Add Group"
                         change:^BOOL {
                           added = [RDLTablixStructure addGroupWithExpression:expression
                                                                    placement:placement
                                                                     toMember:member
                                                                         axis:axis
                                                                     inTablix:tablix
                                                                       report:report];
                           return added != nil;
                         }];
  return added;
}

- (BOOL)deleteGroup:(RDLTablixMember *)member
          withLines:(BOOL)withLines
               axis:(RDLTablixAxis)axis
           ofTablix:(RDLTablix *)tablix {
  return [self changeStructureOfTablix:tablix
                                action:@"Delete Group"
                                change:^BOOL {
                                  return [RDLTablixStructure deleteGroup:member
                                                               withLines:withLines
                                                                    axis:axis
                                                                inTablix:tablix];
                                }];
}

// Outermost first, each followed by those inside it, as the groups pane lists them.
static void RDLCollectGroupsInOrder(NSArray<RDLTablixMember *> *members,
                                    NSMutableArray<RDLTablixMember *> *into) {
  for (RDLTablixMember *member in members) {
    if ([member.groupName length])
      [into addObject:member];
    RDLCollectGroupsInOrder(member.members, into);
  }
}

- (BOOL)moveGroup:(RDLTablixMember *)group
          toIndex:(NSUInteger)index
             axis:(RDLTablixAxis)axis
         ofTablix:(RDLTablix *)tablix {
  RDLTablixHierarchy *hierarchy = [RDLTablixStructure hierarchyOfTablix:tablix axis:axis];
  NSMutableArray<RDLTablixMember *> *groups = [NSMutableArray array];
  RDLCollectGroupsInOrder(hierarchy.members, groups);
  NSUInteger from = [groups indexOfObjectIdenticalTo:group];
  if (from == NSNotFound || [groups count] == 0)
    return NO;
  // The index is where it would go before it is taken out of the list.
  NSUInteger to = MIN(index > from ? index - 1 : index, [groups count] - 1);
  if (to == from)
    return NO;
  // Only nested groups can trade places; a details group groups on nothing.
  for (NSUInteger i = MIN(from, to); i < MAX(from, to); i++)
    if ([[hierarchy pathToMember:groups[i + 1]] indexOfObjectIdenticalTo:groups[i]] == NSNotFound ||
        [groups[i].groupExpressions count] == 0 || [groups[i + 1].groupExpressions count] == 0)
      return NO;
  return [self changeStructureOfTablix:tablix
                                action:@"Re-nest Group"
                                change:^BOOL {
                                  NSInteger step = to > from ? 1 : -1;
                                  for (NSInteger i = (NSInteger)from; i != (NSInteger)to; i += step)
                                    [RDLTablixStructure exchangeGroup:groups[(NSUInteger)i]
                                                            withGroup:groups[(NSUInteger)(i + step)]
                                                                 axis:axis
                                                             inTablix:tablix];
                                  return YES;
                                }];
}

- (RDLTablixMember *)addTotalBesideGroup:(RDLTablixMember *)member
                                   after:(BOOL)after
                                    axis:(RDLTablixAxis)axis
                                ofTablix:(RDLTablix *)tablix {
  RDLReport *report = self.document.report;
  __block RDLTablixMember *added = nil;
  [self changeStructureOfTablix:tablix
                         action:@"Add Total"
                         change:^BOOL {
                           added = [RDLTablixStructure addTotalBesideGroup:member
                                                                     after:after
                                                                      axis:axis
                                                                  inTablix:tablix
                                                                    report:report];
                           return added != nil;
                         }];
  return added;
}

- (BOOL)setName:(NSString *)name
    expressions:(NSArray<RDLValue *> *)expressions
        filters:(NSArray<RDLFilter *> *)filters
        ofGroup:(RDLTablixMember *)member
           axis:(RDLTablixAxis)axis
       ofTablix:(RDLTablix *)tablix {
  return [self setName:name expressions:expressions filters:filters settings:nil ofGroup:member axis:axis
              ofTablix:tablix];
}

- (BOOL)setName:(NSString *)name
    expressions:(NSArray<RDLValue *> *)expressions
        filters:(NSArray<RDLFilter *> *)filters
       settings:(RDLTablixMember *)settings
        ofGroup:(RDLTablixMember *)member
           axis:(RDLTablixAxis)axis
       ofTablix:(RDLTablix *)tablix {
  RDLReport *report = self.document.report;
  NSMutableArray<NSString *> *sources = [NSMutableArray array], *was = [NSMutableArray array];
  for (RDLValue *expression in expressions)
    [sources addObject:[expression source] ?: @""];
  for (RDLValue *expression in member.groupExpressions)
    [was addObject:[expression source] ?: @""];
  BOOL sameGrouping = [name isEqualToString:member.groupName] && [sources isEqualToArray:was] &&
                      [filters isEqualToArray:member.filters];
  // One change, so one snapshot undoes both; the grouping first, since it can be refused.
  return [self changeStructureOfTablix:tablix
                                action:@"Group Properties"
                                change:^BOOL {
                                  BOOL grouped = NO;
                                  if (!sameGrouping) {
                                    grouped = [RDLTablixStructure setName:name
                                                              expressions:expressions
                                                                  filters:filters
                                                                  ofGroup:member
                                                                     axis:axis
                                                                 inTablix:tablix
                                                                   report:report];
                                    if (!grouped)
                                      return NO;
                                  }
                                  BOOL settled = settings != nil && RDLTakeGroupSettings(member, settings);
                                  return grouped || settled;
                                }];
}

NSArray<NSString *> *RDLGroupSettingKeys(void) {
  return @[ @"sortExpressions", @"pageBreak", @"resetPageNumber", @"pageBreakDisabled", @"pageName", @"hidden",
            @"toggleItem", @"keepTogether", @"variables" ];
}

// As the file would say them: an expression by its source, a sort row by row.
static BOOL RDLSettingsEqual(id a, id b) {
  if (a == b)
    return YES;
  if ([a isKindOfClass:[RDLValue class]] || [b isKindOfClass:[RDLValue class]])
    return [([(RDLValue *)a source] ?: @"") isEqualToString:([(RDLValue *)b source] ?: @"")];
  if ([a isKindOfClass:[NSArray class]] || [b isKindOfClass:[NSArray class]]) {
    id first = [a firstObject] ?: [b firstObject];
    return [first isKindOfClass:[RDLVariable class]] ? RDLVariablesEqual(a ?: @[], b ?: @[])
                                                      : RDLSortExpressionsEqual(a ?: @[], b ?: @[]);
  }
  if ([a isKindOfClass:[NSString class]] || [b isKindOfClass:[NSString class]])
    return [([a length] ? a : @"") isEqualToString:([b length] ? b : @"")];
  return [a isEqual:b];
}

BOOL RDLGroupHasSettings(RDLTablixMember *member, RDLTablixMember *settings) {
  for (NSString *key in RDLGroupSettingKeys())
    if (!RDLSettingsEqual([member valueForKey:key], [settings valueForKey:key]))
      return NO;
  return YES;
}

// YES when any differed.
static BOOL RDLTakeGroupSettings(RDLTablixMember *member, RDLTablixMember *settings) {
  BOOL changed = NO;
  for (NSString *key in RDLGroupSettingKeys()) {
    id wanted = [settings valueForKey:key];
    if (RDLSettingsEqual([member valueForKey:key], wanted))
      continue;
    if ([wanted isKindOfClass:[NSArray class]])
      wanted = [wanted mutableCopy];
    if ([wanted isKindOfClass:[NSString class]] && [wanted length] == 0)
      wanted = nil;
    [member setValue:wanted forKey:key];
    changed = YES;
  }
  return changed;
}

- (BOOL)replaceTablix:(RDLTablix *)tablix withEdited:(RDLTablix *)edited {
  if (![edited isKindOfClass:[RDLTablix class]] || edited == tablix)
    return NO;
  NSString *copy = [RDLEditor XMLStringForItem:edited];
  return [self changeStructureOfTablix:tablix
                                action:@"Edit Table"
                                change:^BOOL {
                                  if ([copy isEqualToString:[RDLEditor XMLStringForItem:tablix]])
                                    return NO;
                                  RDLTransplantTablix(tablix, edited);
                                  return YES;
                                }];
}

@end
