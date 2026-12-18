/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// A tablix expanded for its data into rows and columns, with its page rules
// applied.
#import "RDLLayoutEngine.h"
#import "RDLReport.h"
#import "RDLExpression.h"
#import <math.h>
#import "RDLTextAttributes.h"
#import "RDLMarkup.h"
#import "RDLCode.h"
#import "RDLParameterValues.h"
#import "RDLDataProvider.h"
#import "RDLLayoutInternal.h"

static BOOL RDLPeersHaveRows(NSArray<RDLTablixMember *> *peers, NSArray *rows, BOOL dataIsEmpty,
                             RDLEvalScope *scope) {
  if (dataIsEmpty)
    return NO;
  BOOL anyGroup = NO;
  for (RDLTablixMember *peer in peers) {
    if ([peer.groupName length] == 0)
      continue;
    anyGroup = YES;
    NSUInteger n = [peer.groupExpressions count] ? [RDLGroupInstances(peer, rows, scope) count]
                                                 : [RDLApplyFilters(rows, peer.filters, scope) count];
    if (n > 0)
      return YES;
  }
  return !anyGroup;
}

// Build the rendered column list from TablixColumnHierarchy. Returns nil when
// there is no dynamic column group (static layout keeps the fast path).
static BOOL RDLAnyDynamicMember(NSArray<RDLTablixMember *> *members) {
  for (RDLTablixMember *m in members) {
    if ([m.groupName length] && [m.groupExpressions count])
      return YES;
    if ([m.members count] && RDLAnyDynamicMember(m.members))
      return YES;
  }
  return NO;
}

// Recursively expand column members into leaf plan entries. `leafStart` is the
// body-column index of the first leaf under `members`; each dynamic group
// instance re-expands the same underlying body columns.
static void RDLColPlanWalk(NSArray<RDLTablixMember *> *members, NSArray *dataRows, RDLTablix *tab,
                            RDLEvalScope *scope, NSArray<RDLColHeaderNode *> *chain,
                            NSInteger leafStart, NSMutableArray *plan) {
  NSArray<RDLTablixColumn *> *cols = tab.tablixBody.columns;
  NSInteger leaf = leafStart;
  for (RDLTablixMember *m in members) {
    BOOL nested = [m.members count] > 0;
    NSInteger count = nested ? RDLLeafCount(m.members) : 1;
    BOOL dynamic = [m.groupName length] && [m.groupExpressions count];
    // A group's Hidden is decided per instance, below; a static member's in
    // the scope of the columns around it.
    if (!dynamic && RDLIsHiddenInGroup(m.hidden, dataRows, nil, scope)) {
      leaf += count;
      continue;
    }
    // HideIfNoRows: skipped like a hidden member, and like a hidden one it
    // still consumes its leaves: the body columns are matched to members by
    // position, so a member that is not drawn must still be counted.
    if (m.hideIfNoRows && !RDLPeersHaveRows(members, dataRows, [dataRows count] == 0, scope)) {
      leaf += count;
      continue;
    }
    CGFloat w = leaf < (NSInteger)[cols count] ? cols[(NSUInteger)leaf].width : 1.0;
    if (dynamic) {
      NSArray *parts = RDLSortParts(RDLGroupInstances(m, dataRows, scope), m.sortExpressions,
                                    m.groupName, scope);
      for (NSArray *part in parts) {
        if (RDLIsHiddenInGroup(m.hidden, part, m.groupName, scope))
          continue;
        RDLColHeaderNode *node = [[RDLColHeaderNode alloc] init];
        node.item = m.header.item;
        node.size = m.header.size;
        node.leafStart = leaf;
        node.leafCount = count;
        node.rows = part;
        node.groupName = m.groupName;
        NSArray *newChain = [chain arrayByAddingObject:node];
        if (nested) {
          RDLColPlanWalk(m.members, part, tab, scope, newChain, leaf, plan);
        } else {
          RDLColPlanEntry *e = [[RDLColPlanEntry alloc] init];
          e.width = w;
          e.bodyCol = (NSUInteger)leaf;
          e.colRows = part;
          e.headerChain = newChain;
          [plan addObject:e];
        }
      }
    } else {
      RDLColHeaderNode *node = [[RDLColHeaderNode alloc] init];
      node.item = m.header.item;
      node.size = m.header.size;
      node.leafStart = leaf;
      node.leafCount = count;
      node.rows = nil;
      NSArray *newChain = [chain arrayByAddingObject:node];
      if (nested) {
        RDLColPlanWalk(m.members, dataRows, tab, scope, newChain, leaf, plan);
      } else {
        RDLColPlanEntry *e = [[RDLColPlanEntry alloc] init];
        e.width = w;
        e.bodyCol = (NSUInteger)leaf;
        e.headerChain = newChain;
        [plan addObject:e];
      }
    }
    leaf += count;
  }
}

static NSArray<RDLColPlanEntry *> *RDLColumnPlan(RDLTablix *tab, NSArray *dataRows, RDLEvalScope *scope) {
  NSArray<RDLTablixMember *> *members = tab.columnHierarchy.members;
  if ([members count] == 0)
    return nil;
  if (!RDLAnyDynamicMember(members))
    return nil;
  NSMutableArray *plan = [NSMutableArray array];
  RDLColPlanWalk(members, dataRows, tab, scope, @[], 0, plan);
  return plan;
}

// The instances of the column groups around the whole of a span of body
// columns. Two rendered columns belong to one spanning cell when these are the
// same for both: a span inside a group is drawn once per instance of it, and a
// span reaching past a group's columns covers all of its instances at once.
static NSArray<RDLColHeaderNode *> *RDLSpanInstances(RDLColPlanEntry *e, NSInteger first,
                                                     NSInteger span) {
  NSMutableArray *out = [NSMutableArray array];
  for (RDLColHeaderNode *node in e.headerChain)
    if (node.rows != nil && node.leafStart <= first && node.leafStart + node.leafCount >= first + span)
      [out addObject:node];
  return out;
}

static NSMutableArray *RDLBodyCells(RDLTablixRow *bodyRow, NSArray<RDLTablixColumn *> *columns,
                                     CGFloat bodyX, CGFloat height, NSArray<RDLColPlanEntry *> *plan) {
  NSMutableArray *cells = [NSMutableArray array];
  if (bodyRow == nil)
    return cells;
  if (plan) {
    CGFloat px = bodyX;
    NSUInteger i = 0;
    while (i < [plan count]) {
      RDLColPlanEntry *e = plan[i];
      RDLTablixCell *cell = e.bodyCol < [bodyRow.cells count] ? bodyRow.cells[e.bodyCol] : nil;
      NSInteger span = cell.colSpan > 1 ? cell.colSpan : 1;
      NSInteger first = (NSInteger)e.bodyCol;
      // ColSpan: take in the rendered columns that follow, for as long as they
      // are this span's columns in the same instances of the groups around it.
      NSArray<RDLColHeaderNode *> *around = span > 1 ? RDLSpanInstances(e, first, span) : nil;
      CGFloat width = e.width;
      NSUInteger j = i + 1;
      while (span > 1 && j < [plan count]) {
        RDLColPlanEntry *f = plan[j];
        if ((NSInteger)f.bodyCol < first || (NSInteger)f.bodyCol >= first + span ||
            ![RDLSpanInstances(f, first, span) isEqualToArray:around])
          break;
        width += f.width;
        j++;
      }
      RDLTablixCellInst *cix = [[RDLTablixCellInst alloc] init];
      cix.xRel = px;
      cix.width = width;
      cix.height = height;
      cix.item = cell.item;
      cix.rowSpan = cell.rowSpan > 1 ? cell.rowSpan : 1;
      // A spanning cell reads the rows of the groups around the whole span --
      // none, when it reaches past every column group.
      NSArray<RDLColHeaderNode *> *scopes = span > 1 ? around : e.headerChain;
      cix.colRows = span > 1 ? [[around lastObject] rows] : e.colRows;
      NSMutableDictionary *byName = [NSMutableDictionary dictionary];
      for (RDLColHeaderNode *node in scopes)
        if ([node.groupName length] && node.rows)
          byName[node.groupName] = node.rows;
      cix.colRowsByName = byName;
      [cells addObject:cix];
      px += width;
      i = j;
    }
    return cells;
  }
  NSUInteger n = [columns count];
  NSUInteger ci = 0;
  CGFloat x = bodyX;
  while (ci < n) {
    RDLTablixCell *cell = ci < [bodyRow.cells count] ? bodyRow.cells[ci] : nil;
    NSInteger span = cell.colSpan > 1 ? cell.colSpan : 1;
    CGFloat w = 0;
    for (NSInteger s = 0; s < span && ci + (NSUInteger)s < n; s++)
      w += columns[ci + (NSUInteger)s].width;
    RDLTablixCellInst *cix = [[RDLTablixCellInst alloc] init];
    cix.xRel = x;
    cix.width = w;
    cix.height = height;
    cix.item = cell.item;
    cix.rowSpan = cell.rowSpan > 1 ? cell.rowSpan : 1;
    [cells addObject:cix];
    x += w;
    ci += (NSUInteger)MAX(span, 1);
  }
  return cells;
}

// Rows shared between a row instance and a column instance (pointer identity;
// both sides are subsets of the same dataset row array).
NSArray *RDLIntersectRows(NSArray *rowsA, NSArray *colRows) {
  if (rowsA == nil)
    return colRows;
  NSMutableArray *out = [NSMutableArray array];
  for (id r in rowsA) {
    if ([colRows indexOfObjectIdenticalTo:r] != NSNotFound)
      [out addObject:r];
  }
  return out;
}

// The group row sets in force for one cell: the row groups around its row,
// and the column groups over its column.
NSDictionary<NSString *, NSArray *> *RDLNamedRowsFor(RDLTablixInst *inst,
                                                            RDLTablixCellInst *cell) {
  if ([cell.colRowsByName count] == 0)
    return inst.groupRowsByName;
  NSMutableDictionary *named = [inst.groupRowsByName mutableCopy] ?: [NSMutableDictionary dictionary];
  [named addEntriesFromDictionary:cell.colRowsByName];
  return named;
}

// What a data region nested in a cell reads: the cell's own instance, and in a
// crosstab only the part of it that is in the cell's column.
NSArray *RDLRegionRowsFor(RDLTablixInst *inst, RDLTablixCellInst *cell) {
  NSArray *base = cell.regionRows ?: inst.regionRows ?: inst.groupRows ?: @[];
  return cell.colRows ? RDLIntersectRows(base, cell.colRows) : base;
}

// Runs `body` with the scope as a cell sees it when it is placed: its row's
// data, groups and variables, and in a crosstab its column's; then puts the
// scope back.
// Runs `body` in the scope a cell sees when it is placed: its row's data,
// groups and variables, and in a crosstab its column's. The scope it is given
// is the cell's; the one passed in is left alone.
static void RDLInCellScope(RDLTablixInst *inst, RDLTablixCellInst *cell, RDLEvalScope *scope,
                           void (^body)(RDLEvalScope *)) {
  body([scope scopeBy:^(RDLEvalScope *in) {
    if (inst.variableValues)
      in.variableValues = inst.variableValues;
    if (inst.row)
      in.row = inst.row;
    if (inst.groupRows)
      in.groupRows = inst.groupRows;
    in.rowNumber = inst.rowNumber;
    in.regionRowNumber = inst.regionRowNumber;
    in.activeScopes = inst.activeScopes;
    in.recursionLevel = inst.recursionLevel;
    in.recursiveRows = inst.recursiveRows;
    in.groupRowsByName = RDLNamedRowsFor(inst, cell);
    in.nestedRegionRows = RDLRegionRowsFor(inst, cell);
    if (cell.colRows) {
      NSArray *base = inst.groupRows ?: (inst.row ? @[ inst.row ] : nil);
      NSArray *inter = RDLIntersectRows(base, cell.colRows);
      in.groupRows = inter;
      in.row = [inter firstObject];
    }
  }]);
}

// How tall one cell's contents want to be, evaluated as they will be when the
// cell is placed: in its row's scope, and in a crosstab in its column's too.
// `height` is what the cell is being fitted to: the row, or for a cell that
// spans rows, the rows it spans. A cell's own height can be taller than the row
// it is measured with -- a crosstab corner is as tall as every header tier --
// and measuring it at that height stretched the first tier to match.
static CGFloat RDLMeasureCell(RDLTablixInst *inst, RDLTablixCellInst *cell, CGFloat height,
                              RDLEvalScope *scope, CGFloat bodyAvail) {
  __block CGFloat need = 0;
  RDLInCellScope(inst, cell, scope, ^(RDLEvalScope *cellScope) {
    // Measured at the size it is placed at: an item in a cell takes the cell's
    // box, and has no height of its own for a text box to grow from or shrink to.
    RDLItem *contents = cell.item;
    CGFloat savedW = contents.width, savedH = contents.height;
    contents.width = cell.width;
    contents.height = height;
    need = RDLItemContentHeight(contents, cell.width, 0, cellScope, bodyAvail);
    contents.width = savedW;
    contents.height = savedH;
  });
  return need;
}

// Makes a row shorter, and the cells that were as tall as it with it.
static void RDLShrinkRow(RDLTablixInst *inst, CGFloat height) {
  if (height >= inst.height)
    return;
  for (RDLTablixCellInst *cell in inst.cells)
    if (!cell.skip && cell.rowSpan <= 1 && fabs(cell.height - inst.height) < 1e-6)
      cell.height = height;
  inst.height = height;
}

// Makes a row taller, and the cells that were as tall as it with it.
static void RDLGrowRow(RDLTablixInst *inst, CGFloat height) {
  if (height <= inst.height)
    return;
  for (RDLTablixCellInst *cell in inst.cells)
    if (!cell.skip && cell.rowSpan <= 1 && fabs(cell.height - inst.height) < 1e-6)
      cell.height = height;
  inst.height = height;
}

static void RDLApplyRowSpan(NSArray<RDLTablixInst *> *insts) {
  for (NSUInteger i = 0; i < [insts count]; i++) {
    for (RDLTablixCellInst *cell in insts[i].cells) {
      if (cell.rowSpan <= 1)
        continue;
      CGFloat h = 0;
      for (NSInteger k = 0; k < cell.rowSpan && i + (NSUInteger)k < [insts count]; k++)
        h += insts[i + (NSUInteger)k].height;
      cell.height = h;
      for (NSInteger k = 1; k < cell.rowSpan && i + (NSUInteger)k < [insts count]; k++) {
        for (RDLTablixCellInst *c in insts[i + (NSUInteger)k].cells) {
          if (fabs(c.xRel - cell.xRel) < 1e-6)
            c.skip = YES;
        }
      }
    }
  }
}

// How close to a page boundary counts as on it, so that arithmetic noise does
// not leave a row a hair above the boundary it was moved to.

// Which body slice -- which printed page, before horizontal chunks -- a point
// in continuous body coordinates falls on, and how far down that slice it is.
NSInteger RDLSliceIndex(CGFloat y, CGFloat bodyAvail) {
  return (NSInteger)floor((y + RDLPageEpsilon) / bodyAvail);
}
CGFloat RDLIntoSlice(CGFloat y, CGFloat bodyAvail) {
  return y - (CGFloat)RDLSliceIndex(y, bodyAvail) * bodyAvail;
}

// PageBreak/Disabled switches a break off; it is evaluated against the row the
// break belongs to, so a group can break for some instances and not others.
RDLPageBreakLocation RDLEffectiveBreak(RDLPageBreakLocation loc, RDLValue *disabled, id row,
                                              RDLEvalScope *scope) {
  if (disabled == nil)
    return loc;
  return RDLIsTrue(RDLEvalRow(disabled, row, scope)) ? RDLPageBreakLocationNone : loc;
}
BOOL RDLBreaksAtStart(RDLPageBreakLocation loc) {
  return loc == RDLPageBreakLocationStart || loc == RDLPageBreakLocationStartAndEnd;
}
BOOL RDLBreaksAtEnd(RDLPageBreakLocation loc) {
  return loc == RDLPageBreakLocationEnd || loc == RDLPageBreakLocationStartAndEnd;
}
// Report Builder's "between each instance of a group", with "also at the
// start" and "also at the end" on top of it: every group break location but
// None breaks between instances.
static BOOL RDLBreaksBetween(RDLPageBreakLocation loc) {
  return RDLBreaksAtStart(loc) || RDLBreaksAtEnd(loc) || loc == RDLPageBreakLocationBetween;
}

// The header rows a tablix repeats at the top of every page it continues onto:
// the run of RepeatOnNewPage rows it starts with.
NSUInteger RDLRepeatedHeaderCount(NSArray<RDLTablixInst *> *insts) {
  NSUInteger n = 0;
  while (n < [insts count] && insts[n].repeatOnNewPage)
    n++;
  return n;
}

static NSArray *RDLEmitRuns(RDLTablixMember *m, RDLTablixRow *bodyRow, NSArray *currentRows,
                             BOOL dynamic, id row, NSArray *groupRows, RDLTablix *tab,
                             NSArray<NSString *> *scopeNames,
                             CGFloat headerW, NSArray<RDLColPlanEntry *> *plan) {
  CGFloat h = bodyRow.height > 0 ? bodyRow.height : 0.28;
  BOOL repeat = m.repeatOnNewPage || (tab.repeatColumnHeaders && m.keepWithGroup == RDLKeepWithGroupAfter &&
                                      [m.groupName length] == 0);
  NSArray *runs = dynamic ? ([currentRows count] ? currentRows : @[ @{} ])
                          : @[ row ?: [NSNull null] ];
  NSMutableArray *local = [NSMutableArray array];
  NSInteger ordinal = 0;
  for (id r in runs) {
    RDLTablixInst *inst = [[RDLTablixInst alloc] init];
    inst.height = h;
    inst.repeatOnNewPage = repeat && !dynamic;
    inst.keepWithNext = !dynamic && (repeat || m.keepWithGroup == RDLKeepWithGroupAfter);
    inst.keepWithPrevious = !dynamic && m.keepWithGroup == RDLKeepWithGroupBefore;
    inst.cells = RDLBodyCells(bodyRow, tab.tablixBody.columns, headerW, h, plan);
    inst.row = (r == [NSNull null]) ? nil : r;
    inst.groupRows = groupRows;
    inst.regionRows = (dynamic && r != [NSNull null]) ? @[ r ] : groupRows;
    inst.rowNumber = ++ordinal;
    inst.detail = dynamic && r != [NSNull null];
    inst.activeScopes = scopeNames;
    [local addObject:inst];
  }
  return local;
}

static void RDLCollectSubtree(NSString *key, NSDictionary<NSString *, NSArray *> *rowsByKey,
                               NSDictionary<NSString *, NSArray<NSString *> *> *childKeys,
                               NSMutableSet<NSString *> *seen, NSMutableArray *into) {
  if (key == nil || [seen containsObject:key])
    return;
  [seen addObject:key];
  [into addObjectsFromArray:rowsByKey[key] ?: @[]];
  for (NSString *child in childKeys[key] ?: @[])
    RDLCollectSubtree(child, rowsByKey, childKeys, seen, into);
}

static void RDLAppendRecursive(NSString *key, NSInteger level,
                                NSDictionary<NSString *, NSArray *> *rowsByKey,
                                NSDictionary<NSString *, NSArray<NSString *> *> *childKeys,
                                NSMutableSet<NSString *> *placed,
                                NSMutableArray<RDLRecursiveNode *> *into) {
  if (key == nil || [placed containsObject:key])
    return;
  [placed addObject:key];
  RDLRecursiveNode *node = [[RDLRecursiveNode alloc] init];
  node.rows = rowsByKey[key] ?: @[];
  node.level = level;
  NSMutableArray *subtree = [NSMutableArray array];
  RDLCollectSubtree(key, rowsByKey, childKeys, [NSMutableSet set], subtree);
  node.subtreeRows = subtree;
  [into addObject:node];
  for (NSString *child in childKeys[key] ?: @[])
    RDLAppendRecursive(child, level + 1, rowsByKey, childKeys, placed, into);
}

static NSArray<RDLRecursiveNode *> *RDLRecursiveOrder(NSArray<NSArray *> *parts,
                                                        RDLTablixMember *m,
                                                        RDLEvalScope *scope) {
  RDLValue *keyExpr = [m.groupExpressions firstObject];
  NSMutableArray<NSString *> *keys = [NSMutableArray array];
  NSMutableDictionary<NSString *, NSArray *> *rowsByKey = [NSMutableDictionary dictionary];
  NSMutableDictionary<NSString *, NSMutableArray<NSString *> *> *childKeys =
      [NSMutableDictionary dictionary];
  NSMutableArray<NSString *> *parentOf = [NSMutableArray array];

  for (NSArray *part in parts) {
    id row = [part firstObject];
    NSString *key = RDLAsStr(RDLEvalRow(keyExpr, row, scope)) ?: @"";
    if (rowsByKey[key] == nil) {
      rowsByKey[key] = part;
      [keys addObject:key];
      [parentOf addObject:RDLAsStr(RDLEvalRow(m.parentExpression, row, scope)) ?: @""];
    }
  }
  for (NSUInteger i = 0; i < [keys count]; i++) {
    NSString *parent = parentOf[i];
    if ([parent length] == 0 || rowsByKey[parent] == nil || [parent isEqualToString:keys[i]])
      continue; // a root, an orphan, or its own parent
    NSMutableArray *kids = childKeys[parent];
    if (kids == nil)
      childKeys[parent] = kids = [NSMutableArray array];
    [kids addObject:keys[i]];
  }

  NSMutableArray<RDLRecursiveNode *> *out = [NSMutableArray array];
  NSMutableSet<NSString *> *placed = [NSMutableSet set];
  for (NSUInteger i = 0; i < [keys count]; i++) {
    NSString *parent = parentOf[i];
    BOOL isRoot = [parent length] == 0 || rowsByKey[parent] == nil ||
                  [parent isEqualToString:keys[i]];
    if (isRoot)
      RDLAppendRecursive(keys[i], 0, rowsByKey, childKeys, placed, out);
  }
  // Anything still unplaced sits in a cycle; emit it rather than lose it.
  for (NSUInteger i = 0; i < [keys count]; i++)
    RDLAppendRecursive(keys[i], 0, rowsByKey, childKeys, placed, out);
  return out;
}

static NSArray *RDLWalkMembers(NSArray<RDLTablixMember *> *list, NSArray *currentRows, CGFloat headerX,
                                NSInteger leafStart, RDLTablix *tab, RDLEvalScope *scope, CGFloat headerW,
                                NSArray<RDLColPlanEntry *> *plan, NSArray<NSString *> *scopeNames,
                                BOOL dataIsEmpty);

// A member's TablixHeader, beside the rows it heads: a cell in the header column
// at its level, as tall as all of those rows together and measured against
// them. A group's heads each of its instances; a static member's -- a subtotal's
// label, say -- heads its own rows.
static void RDLPrependMemberHeader(RDLTablixMember *m, NSArray<RDLTablixInst *> *insts, CGFloat headerX,
                                   CGFloat headerW, NSArray *regionRows) {
  if (m.header == nil || [insts count] == 0)
    return;
  CGFloat height = 0;
  for (RDLTablixInst *ci in insts)
    height += ci.height;
  RDLTablixCellInst *hc = [[RDLTablixCellInst alloc] init];
  hc.xRel = headerX;
  hc.width = m.header.size > 0 ? m.header.size : headerW;
  hc.height = height;
  hc.item = m.header.item;
  hc.rowHeader = YES;
  hc.regionRows = regionRows;
  hc.rowSpan = (NSInteger)[insts count];
  RDLTablixInst *first = insts[0];
  NSMutableArray *cells = [NSMutableArray arrayWithObject:hc];
  [cells addObjectsFromArray:first.cells];
  first.cells = cells;
}

static NSArray *RDLWalkMembers(NSArray<RDLTablixMember *> *list, NSArray *currentRows, CGFloat headerX,
                                NSInteger leafStart, RDLTablix *tab, RDLEvalScope *scope, CGFloat headerW,
                                NSArray<RDLColPlanEntry *> *plan, NSArray<NSString *> *scopeNames,
                                BOOL dataIsEmpty) {
  NSMutableArray *out = [NSMutableArray array];
  NSInteger leaf = leafStart;
  RDLTablixBody *body = tab.tablixBody;
  for (RDLTablixMember *m in list) {
    BOOL nested = [m.members count] > 0;
    NSInteger count = nested ? RDLLeafCount(m.members) : 1;
    BOOL hasGroup = [m.groupName length] > 0;
    // A group adds its name to the chain for everything inside it.
    NSArray<NSString *> *innerScopes =
        hasGroup ? [(scopeNames ?: @[]) arrayByAddingObject:m.groupName] : (scopeNames ?: @[]);
    NSArray *exprs = m.groupExpressions;
    CGFloat childX = headerX + m.header.size;
    // A group's Hidden -- a group instance's, or a detail row's -- is decided
    // per instance, below. A static member's is decided in the scope of the
    // group around it, so a total can hide itself when that group's is zero.
    if (!hasGroup && RDLIsHiddenInGroup(m.hidden, currentRows, nil, scope)) {
      leaf += count;
      continue;
    }
    // HideIfNoRows: skipped like a hidden member, and like a hidden one it
    // still consumes its leaves: the body rows are matched to members by
    // position, so a member that is not drawn must still be counted.
    if (m.hideIfNoRows && !RDLPeersHaveRows(list, currentRows, dataIsEmpty, scope)) {
      leaf += count;
      continue;
    }

    if (hasGroup && [exprs count]) {
      NSArray *parts = RDLSortParts(RDLGroupInstances(m, currentRows, scope), m.sortExpressions,
                                    m.groupName, scope);
      // Group/Parent: the same partitions, ordered as a tree and each carrying
      // its depth.
      NSArray<RDLRecursiveNode *> *nodes =
          m.parentExpression ? RDLRecursiveOrder(parts, m, scope) : nil;
      if (nodes) {
        NSMutableArray *ordered = [NSMutableArray array];
        for (RDLRecursiveNode *n in nodes)
          [ordered addObject:n.rows];
        parts = ordered;
      }
      NSInteger partIndex = 0;
      NSInteger shown = 0;
      RDLTablixInst *endsGroup = nil;
      for (NSArray *part in parts) {
        RDLRecursiveNode *node = nodes ? nodes[(NSUInteger)partIndex] : nil;
        // This instance's Variables, in scope for its Hidden and for everything
        // inside it -- the groups within it work theirs out on top of these.
        NSDictionary *outerVariables = scope.variableValues;
        NSDictionary *groupVariables = RDLGroupVariables(m, part, outerVariables, scope);
        scope.variableValues = groupVariables;
        BOOL hiddenInstance = RDLIsHiddenInGroup(m.hidden, part, m.groupName, scope);
        NSArray *childInsts =
            hiddenInstance ? nil
            : nested       ? RDLWalkMembers(m.members, part, childX, leaf, tab, scope, headerW, plan,
                                            innerScopes, NO)
                           : RDLEmitRuns(m, leaf < (NSInteger)[body.rows count] ? body.rows[leaf] : nil,
                                         part, NO, [part firstObject], part, tab, innerScopes,
                                         headerW, plan);
        scope.variableValues = outerVariables;
        if (hiddenInstance) {
          partIndex += 1;
          continue;
        }
        for (RDLTablixInst *ci in childInsts) {
          if (node == nil)
            continue;
          ci.recursionLevel = node.level;
          ci.recursiveRows = node.subtreeRows;
        }
        if ([childInsts count] == 0) {
          partIndex += 1;
          continue;
        }
        RDLTablixInst *first = childInsts[0];
        RDLPrependMemberHeader(m, childInsts, headerX, headerW, part);
        if (m.keepTogether)
          first.keepTogetherCount = MAX(first.keepTogetherCount, [childInsts count]);
        RDLPageBreakLocation brk =
            RDLEffectiveBreak(m.pageBreak, m.pageBreakDisabled, [part firstObject], scope);
        if (shown > 0 && RDLBreaksBetween(brk))
          first.pageBreakBefore = YES;
        if (shown == 0 && RDLBreaksAtStart(brk))
          first.pageBreakBefore = YES;
        endsGroup = RDLBreaksAtEnd(brk) ? [childInsts lastObject] : nil;
        if (first.pageBreakBefore) {
          first.resetPageNumber = first.resetPageNumber || m.resetPageNumber;
          if (m.pageName != nil)
            first.pageName = RDLAsStr(RDLEvalRow(m.pageName, [part firstObject], scope));
        }
        for (RDLTablixInst *ci in childInsts) {
          if (ci.variableValues == nil && groupVariables != outerVariables)
            ci.variableValues = groupVariables;
          if (ci.groupRows == nil)
            ci.groupRows = part;
          if (ci.row == nil)
            ci.row = [part firstObject];
          NSMutableDictionary *named =
              [ci.groupRowsByName mutableCopy] ?: [NSMutableDictionary dictionary];
          if (named[m.groupName] == nil)
            named[m.groupName] = part;
          ci.groupRowsByName = named;
        }
        [out addObjectsFromArray:childInsts];
        partIndex += 1;
        shown += 1;
      }
      endsGroup.pageBreakAfter = YES;
      leaf += count;
      continue;
    }

    if (hasGroup && !nested) {
      // The Details group: its own filters, then its own sort, then each row's
      // Hidden. The placeholder row of an empty dataset is left alone.
      NSArray *details = currentRows;
      if (!dataIsEmpty) {
        details = RDLApplySort(RDLApplyFilters(currentRows, m.filters, scope), m.sortExpressions,
                               scope);
        if (m.hidden != nil) {
          NSMutableArray *visible = [NSMutableArray array];
          for (id row in details)
            if (!RDLIsHiddenInGroup(m.hidden, @[ row ], m.groupName, scope))
              [visible addObject:row];
          details = visible;
        }
        if ([details count] == 0) {
          leaf += 1;
          continue;
        }
      }
      RDLTablixRow *br = leaf < (NSInteger)[body.rows count] ? body.rows[leaf] : body.rows.lastObject;
      [out addObjectsFromArray:RDLEmitRuns(m, br, details, YES, nil, currentRows, tab,
                                            innerScopes, headerW, plan)];
      leaf += 1;
      continue;
    }

    if (nested) {
      NSArray *childInsts = RDLWalkMembers(m.members, currentRows, childX, leaf, tab, scope,
                                            headerW, plan, innerScopes, dataIsEmpty);
      RDLPrependMemberHeader(m, childInsts, headerX, headerW, currentRows);
      [out addObjectsFromArray:childInsts];
      leaf += count;
      continue;
    }

    RDLTablixRow *br = leaf < (NSInteger)[body.rows count] ? body.rows[leaf] : body.rows.lastObject;
    NSArray *runs = RDLEmitRuns(m, br, currentRows, NO, [currentRows firstObject], currentRows, tab, innerScopes,
                                headerW, plan);
    RDLPrependMemberHeader(m, runs, headerX, headerW, currentRows);
    [out addObjectsFromArray:runs];
    leaf += 1;
  }
  return out;
}

// GroupsBeforeRowHeaders and LayoutDirection: where the columns go. The first
// instances of the outermost column group may come before the row headers,
// and a right-to-left tablix is the left-to-right one mirrored, row headers
// and all. Worked on the finished cells, so everything that measured or
// matched them by position has already done so.
static void RDLArrangeColumns(NSArray<RDLTablixInst *> *insts, RDLTablix *tab,
                              NSArray<RDLColPlanEntry *> *plan, CGFloat headerW) {
  CGFloat before = 0;
  if (tab.groupsBeforeRowHeaders > 0 && plan != nil && headerW > 0) {
    NSMutableArray<RDLColHeaderNode *> *instances = [NSMutableArray array];
    for (RDLColPlanEntry *e in plan) {
      RDLColHeaderNode *outermost = nil;
      for (RDLColHeaderNode *node in e.headerChain)
        if (node.rows != nil) {
          outermost = node;
          break;
        }
      if (outermost == nil)
        break;
      if ([instances indexOfObjectIdenticalTo:outermost] == NSNotFound) {
        if ((NSInteger)[instances count] == tab.groupsBeforeRowHeaders)
          break;
        [instances addObject:outermost];
      }
      before += e.width;
    }
  }
  BOOL mirrored = tab.layoutDirection == RDLLayoutDirectionRTL;
  if (before <= 0 && !mirrored)
    return;
  CGFloat total = 0;
  for (RDLTablixInst *inst in insts)
    for (RDLTablixCellInst *cell in inst.cells)
      total = MAX(total, cell.xRel + cell.width);
  for (RDLTablixInst *inst in insts)
    for (RDLTablixCellInst *cell in inst.cells) {
      CGFloat x = cell.xRel;
      if (before > 0) {
        if (x < headerW - 1e-6)
          x += before;
        else if (x < headerW + before - 1e-6)
          x -= headerW;
      }
      if (mirrored)
        x = total - x - cell.width;
      cell.xRel = x;
    }
}

// How much of the tablix a row takes up: its height, or for a row split across
// pages, from its top to the end of its last piece -- what each page leaves
// below its piece, and the header rows repeated above the next, included.
CGFloat RDLRowExtent(RDLTablixInst *inst) {
  RDLRowPiece *last = [inst.pieces lastObject];
  return last ? last.layoutTop + (last.contentBottom - last.contentTop) : inst.height;
}

// The lines a row's text is set in, from the row's top. Only text boxes in the
// row's own cells count: a cell spanning rows belongs to more than this row,
// and what a rectangle holds is cut wherever the page ends.
static NSArray<RDLLineSpan *> *RDLRowLines(RDLTablixInst *inst, RDLEvalScope *scope) {
  NSMutableArray<RDLLineSpan *> *lines = [NSMutableArray array];
  if (scope == nil)
    return lines;
  for (RDLTablixCellInst *cell in inst.cells) {
    if (cell.skip || cell.rowSpan > 1 || ![cell.item isKindOfClass:[RDLTextbox class]])
      continue;
    RDLTextbox *tb = (RDLTextbox *)cell.item;
    RDLInCellScope(inst, cell, scope, ^(RDLEvalScope *cellScope) {
      if (RDLIsHiddenExpr(tb.hidden, cellScope))
        return;
      RDLTextboxLines(tb, cell.width, cell.height > 0 ? cell.height : inst.height, cellScope,
                      ^(CGFloat top, CGFloat bottom) {
                        RDLLineSpan *span = [[RDLLineSpan alloc] init];
                        span.top = top;
                        span.bottom = bottom;
                        [lines addObject:span];
                      });
    });
  }
  return lines;
}

// Where below `from`, and no lower than `limit`, a page can end without cutting
// a line in two: the lowest such place. NO, with `limit` in `cut`, when every
// place between them cuts one.
static BOOL RDLRowCut(NSArray<RDLLineSpan *> *lines, CGFloat from, CGFloat limit, CGFloat *cut) {
  CGFloat at = limit;
  BOOL moved = YES;
  while (moved) {
    moved = NO;
    for (RDLLineSpan *line in lines) {
      if (line.top < at - RDLPageEpsilon && line.bottom > at + RDLPageEpsilon) {
        at = line.top;
        moved = YES;
      }
    }
  }
  BOOL clean = at > from + RDLPageEpsilon;
  *cut = clean ? at : limit;
  return clean;
}

NSArray *RDLApplyPageRules(NSArray<RDLTablixInst *> *insts, CGFloat bodyAvail, CGFloat tablixTop,
                                  RDLEvalScope *scope) {
  if ([insts count] == 0 || bodyAvail <= 0)
    return insts;
  NSInteger firstSlice = RDLSliceIndex(tablixTop, bodyAvail);
  NSUInteger repeatCount = RDLRepeatedHeaderCount(insts);
  CGFloat repeatH = 0;
  for (NSUInteger i = 0; i < repeatCount; i++)
    repeatH += insts[i].height;
  // What has to fit on the page a row starts: the row itself, and the rows it
  // keeps with -- a header with the row below it, a footer with the row above
  // it -- followed along the chain, so a total is not left alone at the top of
  // a page and a group's header not alone at the foot of one.
  NSUInteger count = [insts count];
  NSMutableArray<NSNumber *> *chain = [NSMutableArray arrayWithCapacity:count];
  for (NSUInteger k = 0; k < count; k++)
    [chain addObject:@0];
  for (NSInteger k = (NSInteger)count - 1; k >= 0; k--) {
    CGFloat h = insts[(NSUInteger)k].height;
    if ((NSUInteger)k + 1 < count &&
        (insts[(NSUInteger)k].keepWithNext || insts[(NSUInteger)k + 1].keepWithPrevious))
      h += [chain[(NSUInteger)k + 1] doubleValue];
    chain[(NSUInteger)k] = @(h);
  }
  CGFloat y = 0;
  for (NSUInteger i = 0; i < [insts count]; i++) {
    RDLTablixInst *inst = insts[i];
    if (inst.pageBreakBefore || (i > 0 && insts[i - 1].pageBreakAfter)) {
      CGFloat into = RDLIntoSlice(tablixTop + y, bodyAvail);
      if (into > RDLPageEpsilon)
        y += bodyAvail - into;
    }
    if (inst.keepTogetherCount > 0) {
      CGFloat together = 0;
      for (NSUInteger k = i; k < i + inst.keepTogetherCount && k < count; k++)
        together += insts[k].height;
      CGFloat into = RDLIntoSlice(tablixTop + y, bodyAvail);
      CGFloat remain = bodyAvail - into;
      if (together > remain + 0.001 && together <= bodyAvail + 0.001) {
        if (into > RDLPageEpsilon)
          y += bodyAvail - into;
      }
    }
    // A row is not split, and does not leave the rows it keeps with behind.
    // Without this the row is placed where it lands and drawn across the
    // boundary, which on paper is over the page footer.
    CGFloat need = [chain[i] doubleValue];
    CGFloat into = RDLIntoSlice(tablixTop + y, bodyAvail);
    CGFloat remain = bodyAvail - into;
    if (into > RDLPageEpsilon && need <= bodyAvail + 0.001 && need > remain + 0.001)
      y += remain;
    // A page this tablix continues onto starts with its repeated header rows,
    // which placeTablix draws there. The rows that follow start below them;
    // counting the room here, rather than offsetting the rows when they are
    // drawn, is what keeps the last row on a page out of the page footer.
    if (i >= repeatCount && repeatH > 0 && RDLSliceIndex(tablixTop + y, bodyAvail) > firstSlice) {
      CGFloat at = RDLIntoSlice(tablixTop + y, bodyAvail);
      if (at < repeatH - RDLPageEpsilon)
        y += repeatH - at;
    }
    // A row taller than any page can hold is split: each page takes as much of
    // it as fits, cut between two lines of its text rather than through one,
    // and the next page goes on from there, under the repeated header rows.
    // It used to be drawn across the boundary and cut at the body band, which
    // sliced a line in half.
    inst.pieces = nil;
    CGFloat repeatRoom = i >= repeatCount ? repeatH : 0;
    CGFloat capacity = bodyAvail - repeatRoom;
    CGFloat roomHere = bodyAvail - RDLIntoSlice(tablixTop + y, bodyAvail);
    if (inst.height > roomHere + 0.001 && inst.height > capacity + 0.001 && capacity > RDLPageEpsilon) {
      NSArray<RDLLineSpan *> *lines = RDLRowLines(inst, scope);
      NSMutableArray<RDLRowPiece *> *pieces = [NSMutableArray array];
      CGFloat content = 0, layout = 0;
      while (content < inst.height - RDLPageEpsilon) {
        CGFloat into = RDLIntoSlice(tablixTop + y + layout, bodyAvail);
        CGFloat room = bodyAvail - into;
        if (inst.height - content <= room + 0.001) {
          RDLRowPiece *piece = [[RDLRowPiece alloc] init];
          piece.contentTop = content;
          piece.contentBottom = inst.height;
          piece.layoutTop = layout;
          [pieces addObject:piece];
          break;
        }
        CGFloat cut = content + room;
        BOOL clean = RDLRowCut(lines, content, content + room, &cut);
        if (!clean && [pieces count] == 0 && into > RDLPageEpsilon) {
          // Not one line fits in what is left of this page: the row starts on
          // the next one instead.
          y += room + repeatRoom;
          continue;
        }
        RDLRowPiece *piece = [[RDLRowPiece alloc] init];
        piece.contentTop = content;
        piece.contentBottom = cut;
        piece.layoutTop = layout;
        [pieces addObject:piece];
        content = cut;
        layout += room + repeatRoom;
      }
      if ([pieces count] > 1)
        inst.pieces = pieces;
    }
    inst.yRel = y;
    y += RDLRowExtent(inst);
  }
  return insts;
}

NSArray<RDLTablixInst *> *RDLExpandTablix(RDLTablix *tab, RDLReport *report, RDLEvalScope *scope,
                                                   CGFloat bodyAvail, CGFloat tablixTop) {
  if (tab.tablixBody == nil || [tab.tablixBody.rows count] == 0)
    [tab rebuildTablix];
  RDLTablixBody *body = tab.tablixBody;
  if ([body.rows count] == 0)
    return @[];
  RDLDataSet *ds = [report dataSetNamed:tab.dataSetName];
  // A tablix inside a tablix cell reads that cell's rows -- the detail row or
  // the group it sits in -- when it reads the same dataset, or names none.
  // That is what makes a table in a group's cell a master-detail layout.
  BOOL inCell = scope.nestedRegionRows != nil;
  if (inCell && ds == nil)
    ds = scope.dataSet;
  NSArray *dataRows =
      (inCell && ds == scope.dataSet) ? scope.nestedRegionRows : (ds.rows ?: @[]);
  dataRows = RDLApplyFilters(dataRows, tab.filters, scope);
  dataRows = RDLApplySort(dataRows, tab.sortExpressions, scope);

  if ([dataRows count] == 0 && [tab.noRowsMessage length]) {
    RDLTablixInst *inst = [[RDLTablixInst alloc] init];
    inst.height = tab.rowHeight > 0 ? tab.rowHeight : 0.35;
    RDLTablixCellInst *cell = [[RDLTablixCellInst alloc] init];
    cell.xRel = 0;
    cell.width = tab.width > 0 ? tab.width : 7.5;
    cell.height = inst.height;
    RDLTextbox *tb = [[RDLTextbox alloc] init];
    tb.name = [NSString stringWithFormat:@"%@NoRows", tab.name ?: @"T"];
    tb.value = [RDLValue valueWithSource:tab.noRowsMessage];
    tb.style.fontStyle = RDLFontStyleItalic;
    cell.item = tb;
    inst.cells = [NSMutableArray arrayWithObject:cell];
    inst.groupRows = @[];
    return @[ inst ];
  }

  NSArray *rows = [dataRows count] ? dataRows : @[ @{} ];
  NSArray<RDLColPlanEntry *> *plan = RDLColumnPlan(tab, dataRows, scope);
  NSArray *members = tab.rowHierarchy.members;
  CGFloat headerW = RDLHeaderWidth(members);
  // The outermost scope is the dataset itself, which is what an unqualified
  // InScope("Sales") is asking about.
  NSArray<NSString *> *rootScopes = [ds.name length] ? @[ ds.name ] : @[];
  NSArray *walked;
  if ([members count]) {
    walked = RDLWalkMembers(members, rows, 0, 0, tab, scope, headerW, plan, rootScopes,
                             [dataRows count] == 0);
  } else {
    NSMutableArray *synth = [NSMutableArray array];
    for (NSUInteger i = 0; i < [body.rows count]; i++) {
      RDLTablixMember *m = [[RDLTablixMember alloc] init];
      if (i == 0) {
        m.repeatOnNewPage = YES;
        m.keepWithGroup = RDLKeepWithGroupAfter;
      } else {
        m.groupName = @"Details";
      }
      [synth addObject:m];
    }
    walked = RDLWalkMembers(synth, rows, 0, 0, tab, scope, headerW, plan, rootScopes,
                             [dataRows count] == 0);
  }

  // RowNumber of the region's dataset counts its detail rows as they are shown;
  // a group's header or footer takes the count so far.
  NSInteger regionRow = 0;
  for (RDLTablixInst *inst in walked) {
    if (inst.detail)
      regionRow += 1;
    inst.regionRowNumber = regionRow;
  }

  // Crosstab: emit one column-header row per column-group tier. Consecutive
  // leaves sharing a header node are merged into a single spanning cell.
  NSArray<RDLTablixInst *> *tierRows = nil;
  if (plan) {
    NSUInteger tiers = 0;
    for (RDLColPlanEntry *e in plan)
      tiers = MAX(tiers, [e.headerChain count]);
    NSMutableArray *headerRows = [NSMutableArray array];
    for (NSUInteger t = 0; t < tiers; t++) {
      CGFloat hdrH = 0;
      BOOL anyHdr = NO;
      for (RDLColPlanEntry *e in plan) {
        RDLColHeaderNode *n = t < [e.headerChain count] ? e.headerChain[t] : nil;
        if (n.item) {
          anyHdr = YES;
          hdrH = MAX(hdrH, n.size);
        }
      }
      if (!anyHdr)
        continue;
      if (hdrH <= 0)
        hdrH = 0.28;
      RDLTablixInst *hi = [[RDLTablixInst alloc] init];
      hi.height = hdrH;
      hi.repeatOnNewPage = tab.repeatColumnHeaders;
      hi.cells = [NSMutableArray array];
      CGFloat hx = headerW;
      NSUInteger i = 0;
      while (i < [plan count]) {
        RDLColPlanEntry *e = plan[i];
        RDLColHeaderNode *n = t < [e.headerChain count] ? e.headerChain[t] : nil;
        CGFloat span = e.width;
        NSUInteger j = i + 1;
        while (j < [plan count]) {
          RDLColPlanEntry *e2 = plan[j];
          RDLColHeaderNode *n2 = t < [e2.headerChain count] ? e2.headerChain[t] : nil;
          if (n == nil || n2 != n)
            break;
          span += e2.width;
          j++;
        }
        if (n.item) {
          RDLTablixCellInst *c = [[RDLTablixCellInst alloc] init];
          c.xRel = hx;
          c.width = span;
          c.height = hdrH;
          c.item = n.item;
          c.colRows = n.rows ?: dataRows;
          [hi.cells addObject:c];
        }
        hx += span;
        i = j;
      }
      hi.groupRows = rows;
      [headerRows addObject:hi];
    }
    if ([headerRows count]) {
      tierRows = headerRows;
      NSMutableArray *withHeader = [NSMutableArray arrayWithArray:headerRows];
      [withHeader addObjectsFromArray:walked];
      walked = withHeader;
    }
  }

  // The corner: a grid of cells over the row headers, one row beside each
  // column-header tier of a crosstab (or beside the header row a tablix
  // without column groups starts with), one column over each level of row
  // headers, with RowSpan and ColSpan as in the body. Only its first cell used
  // to be placed, stretched over the whole corner. A corner that does not match
  // the grid is taken leniently: a row's last cell takes the rest of the width,
  // and the last corner row reaches down through the remaining tiers.
  if (headerW > 0 && [tab.cornerRows count]) {
    NSArray<RDLTablixInst *> *beside = tierRows;
    if ([beside count] == 0) {
      RDLTablixInst *headerInst = nil;
      for (RDLTablixInst *r in walked)
        if (r.repeatOnNewPage) {
          headerInst = r;
          break;
        }
      headerInst = headerInst ?: [walked firstObject];
      beside = headerInst ? @[ headerInst ] : @[];
    }
    NSArray<NSNumber *> *levels = [tab.rowHierarchy headerLevelSizes];
    NSUInteger cornerCount = MIN([tab.cornerRows count], [beside count]);
    for (NSUInteger r = 0; r < cornerCount; r++) {
      RDLTablixInst *inst = beside[r];
      NSArray<RDLTablixCell *> *row = tab.cornerRows[r];
      NSMutableArray<RDLTablixCellInst *> *added = [NSMutableArray array];
      CGFloat x = 0;
      for (NSUInteger c = 0; c < [row count] && x < headerW - 1e-6; c++) {
        RDLTablixCell *cc = row[c];
        NSInteger colSpan = MAX(cc.colSpan, 1);
        NSInteger rowSpan = MAX(cc.rowSpan, 1);
        CGFloat width = 0;
        for (NSInteger k = 0; k < colSpan && c + (NSUInteger)k < [levels count]; k++)
          width += [levels[c + (NSUInteger)k] doubleValue];
        if (c + 1 == [row count] || c + (NSUInteger)colSpan >= [levels count])
          width = headerW - x;
        if (r + 1 == cornerCount)
          rowSpan = (NSInteger)([beside count] - r);
        rowSpan = MIN(rowSpan, (NSInteger)([beside count] - r));
        if (cc.item != nil && width > 1e-6) {
          BOOL taken = NO;
          for (RDLTablixCellInst *other in inst.cells)
            if (other.rowHeader && fabs(other.xRel - x) < 1e-6)
              taken = YES;
          if (!taken) {
            RDLTablixCellInst *hc = [[RDLTablixCellInst alloc] init];
            hc.xRel = x;
            hc.width = width;
            CGFloat height = 0;
            for (NSInteger k = 0; k < rowSpan; k++)
              height += beside[r + (NSUInteger)k].height;
            hc.height = height;
            hc.item = cc.item;
            hc.rowHeader = YES;
            hc.rowSpan = rowSpan;
            [added addObject:hc];
          }
        }
        x += width;
      }
      if ([added count]) {
        [added addObjectsFromArray:inst.cells];
        inst.cells = added;
      }
    }
  }

  RDLApplyRowSpan(walked);

  // CanGrow: rows grow so what their cells hold is not clipped. A cell that
  // spans rows -- a RowSpan, or a group's header beside the group's rows -- is
  // measured afterwards, against the rows it spans once they have grown, and
  // what it still needs goes on the last of them. Measured with the first row
  // alone, it stretched that row and left the rest of the group as it was.
  if (scope) {
    RDLEvalScope *measuring = ds ? [scope scopeBy:^(RDLEvalScope *in) { in.dataSet = ds; }] : scope;
    for (RDLTablixInst *inst in walked) {
      // A row grows to its tallest cell, and shrinks to it when every cell
      // holding something is a text box that can shrink.
      CGFloat grown = inst.height, fitted = 0;
      BOOL measured = NO, shrinks = YES;
      for (RDLTablixCellInst *cell in inst.cells) {
        if (cell.skip || cell.rowSpan > 1 || cell.item == nil)
          continue;
        CGFloat need = RDLMeasureCell(inst, cell, inst.height, measuring, bodyAvail);
        grown = MAX(grown, need);
        fitted = MAX(fitted, need);
        measured = YES;
        if (![cell.item isKindOfClass:[RDLTextbox class]] || ![(RDLTextbox *)cell.item canShrink])
          shrinks = NO;
      }
      if (measured && shrinks && fitted < inst.height)
        RDLShrinkRow(inst, fitted);
      else
        RDLGrowRow(inst, grown);
    }
    // Last row first, and within a row the innermost header first, so an
    // outer span is measured over rows its inner spans have already grown.
    for (NSInteger i = (NSInteger)[walked count] - 1; i >= 0; i--) {
      RDLTablixInst *inst = walked[(NSUInteger)i];
      for (RDLTablixCellInst *cell in [inst.cells reverseObjectEnumerator]) {
        if (cell.skip || cell.rowSpan <= 1)
          continue;
        NSUInteger span = MIN((NSUInteger)cell.rowSpan, [walked count] - (NSUInteger)i);
        CGFloat total = 0;
        for (NSUInteger k = 0; k < span; k++)
          total += [(RDLTablixInst *)walked[(NSUInteger)i + k] height];
        if (cell.item) {
          CGFloat need = RDLMeasureCell(inst, cell, total, measuring, bodyAvail);
          if (need > total + 1e-6) {
            RDLTablixInst *last = walked[(NSUInteger)i + span - 1];
            RDLGrowRow(last, last.height + (need - total));
            total = need;
          }
        }
        cell.height = total;
      }
    }
  }
  if (tab.keepTogether && [walked count]) {
    RDLTablixInst *first = walked[0];
    first.keepTogetherCount = MAX(first.keepTogetherCount, [walked count]);
  }
  if (RDLBreaksAtStart(RDLEffectiveBreak(tab.pageBreak, tab.pageBreakDisabled, nil, scope)) &&
      [walked count]) {
    RDLTablixInst *first0 = walked[0];
    first0.pageBreakBefore = YES;
    first0.resetPageNumber = first0.resetPageNumber || tab.resetPageNumber;
    if (tab.pageName != nil && first0.pageName == nil)
      first0.pageName = RDLAsStr(RDLEvalRow(tab.pageName, nil, scope));
  }

  CGFloat y = 0;
  for (RDLTablixInst *inst in walked) {
    inst.yRel = y;
    y += inst.height;
  }
  RDLArrangeColumns(walked, tab, plan, headerW);

  // The row a nested tablix sits in is not split across pages, so page rules
  // inside a cell have nothing to act on -- and measured from the top of the
  // cell they would put breaks in the wrong places.
  return inCell ? walked : RDLApplyPageRules(walked, bodyAvail, tablixTop, scope);
}
