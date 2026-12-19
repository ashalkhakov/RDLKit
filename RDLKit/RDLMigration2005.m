/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// RDL 2005 to 2008: Table, Matrix and List become Tablix, the chart is redesigned, page setup moves under <Page>.
#import "RDLUpgraderSupport.h"
#import "RDLReport.h" // RDLLength, so measurements are parsed in one place

#pragma mark - Style

// 2005 groups border properties by property with a Default; 2010 by edge. A transpose; the Default lands on <Border>.
static void RDLUpgradeBorders(NSXMLElement *style) {
  NSDictionary *sources = @{
    @"BorderStyle" : @"Style",
    @"BorderWidth" : @"Width",
    @"BorderColor" : @"Color"
  };
  // edge element name -> { property -> value }
  NSMutableDictionary<NSString *, NSMutableDictionary *> *edges = [NSMutableDictionary dictionary];
  NSDictionary *edgeNames = @{
    @"Default" : @"Border",
    @"Left" : @"LeftBorder",
    @"Right" : @"RightBorder",
    @"Top" : @"TopBorder",
    @"Bottom" : @"BottomBorder"
  };
  BOOL sawAny = NO;
  for (NSString *groupName in sources) {
    NSXMLElement *group = RDLKid(style, groupName);
    if (group == nil)
      continue;
    sawAny = YES;
    for (NSXMLElement *side in RDLElems(group)) {
      NSString *edge = edgeNames[RDLLN(side)];
      if (edge == nil)
        continue;
      NSMutableDictionary *props = edges[edge];
      if (props == nil) {
        props = [NSMutableDictionary dictionary];
        edges[edge] = props;
      }
      props[sources[groupName]] = RDLTrimmed(side);
    }
    [group detach];
  }
  if (!sawAny)
    return;
  // In the order 2010 documents write them.
  for (NSString *edge in @[ @"Border", @"LeftBorder", @"RightBorder", @"TopBorder", @"BottomBorder" ]) {
    NSDictionary *props = edges[edge];
    if (props == nil)
      continue;
    NSXMLElement *border = RDLNew(edge);
    for (NSString *p in @[ @"Style", @"Width", @"Color" ])
      if (props[p] != nil)
        [border addChild:RDLNewText(p, props[p])];
    [style addChild:border];
  }
}

#pragma mark - Rows and cells

// 2005 omits the cells a ColSpan covers; 2010 keeps placeholders, which the reader's column indexing needs.
static NSXMLElement *RDLUpgradeRow(NSXMLElement *row, NSString *cellsName, NSString *cellName) {
  NSXMLElement *out = RDLNew(@"TablixRow");
  NSXMLElement *height = RDLKid(row, @"Height");
  if (height)
    [out addChild:RDLTake(height)];
  NSXMLElement *cells = RDLNew(@"TablixCells");
  for (NSXMLElement *cell in RDLKids(RDLKid(row, cellsName), cellName)) {
    NSXMLElement *contents = RDLNew(@"CellContents");
    NSXMLElement *items = RDLKid(cell, @"ReportItems");
    for (NSXMLElement *item in RDLElems(items))
      [contents addChild:RDLTake(item)];
    NSInteger span = 1;
    NSXMLElement *colSpan = RDLKid(cell, @"ColSpan");
    if (colSpan) {
      span = MAX([RDLTrimmed(colSpan) integerValue], 1);
      [contents addChild:RDLTake(colSpan)];
    }
    NSXMLElement *rowSpan = RDLKid(cell, @"RowSpan");
    if (rowSpan)
      [contents addChild:RDLTake(rowSpan)];
    NSXMLElement *outCell = RDLNew(@"TablixCell");
    [outCell addChild:contents];
    [cells addChild:outCell];
    for (NSInteger i = 1; i < span; i++)
      [cells addChild:RDLNew(@"TablixCell")];
  }
  [out addChild:cells];
  return out;
}

// A hidden section with a ToggleItem is a 2005 drill-down; 2010 puts its Visibility on the TablixMember.
static void RDLCarryVisibility(NSXMLElement *section, NSXMLElement *member) {
  NSXMLElement *vis = RDLKid(section, @"Visibility");
  if (vis != nil)
    [member addChild:[vis copy]];
}

static NSXMLElement *RDLStaticMember(BOOL repeatOnNewPage, NSString *keepWithGroup) {
  NSXMLElement *m = RDLNew(@"TablixMember");
  if (repeatOnNewPage)
    [m addChild:RDLNewText(@"RepeatOnNewPage", @"true")];
  if (keepWithGroup)
    [m addChild:RDLNewText(@"KeepWithGroup", keepWithGroup)];
  return m;
}

// nil when there is nothing to sort by. Separate because a List sorts beside its grouping, not inside it.
static NSXMLElement *RDLSortExpressionsFrom(NSXMLElement *sorting) {
  if (sorting == nil)
    return nil;
  NSXMLElement *out = RDLNew(@"SortExpressions");
  for (NSXMLElement *by in RDLKids(sorting, @"SortBy")) {
    NSXMLElement *se = RDLNew(@"SortExpression");
    NSXMLElement *expr = RDLKid(by, @"SortExpression");
    [se addChild:RDLNewText(@"Value", expr ? RDLTrimmed(expr) : @"")];
    NSXMLElement *dir = RDLKid(by, @"Direction");
    if (dir)
      [se addChild:RDLNewText(@"Direction", RDLTrimmed(dir))];
    [out addChild:se];
  }
  return [RDLElems(out) count] ? out : nil;
}

static void RDLAddGroup(NSXMLElement *member, NSXMLElement *grouping, NSXMLElement *sorting) {
  if (grouping != nil) {
    NSXMLElement *group = RDLNew(@"Group");
    NSString *name = [[grouping attributeForName:@"Name"] stringValue];
    if ([name length])
      [group addAttribute:[NSXMLNode attributeWithName:@"Name" stringValue:name]];
    NSXMLElement *exprs = RDLKid(grouping, @"GroupExpressions");
    if (exprs)
      [group addChild:RDLTake(exprs)];
    NSXMLElement *filters = RDLKid(grouping, @"Filters");
    if (filters)
      [group addChild:RDLTake(filters)];
    NSXMLElement *pageBreak = RDLKid(grouping, @"PageBreak");
    if (pageBreak)
      [group addChild:RDLTake(pageBreak)];
    [member addChild:group];
  }
  NSXMLElement *sorts = RDLSortExpressionsFrom(sorting);
  if (sorts)
    [member addChild:sorts];
}

#pragma mark - Table

// In step: 2010 requires the hierarchy's leaves to match the body rows one for one, in order.
static NSArray<NSXMLElement *> *RDLTableSectionMembers(NSXMLElement *section, NSMutableArray *rows,
                                                        NSString *keepWithGroup) {
  NSMutableArray *members = [NSMutableArray array];
  if (section == nil)
    return members;
  BOOL repeat = [[RDLTrimmed(RDLKid(section, @"RepeatOnNewPage")) lowercaseString] isEqualToString:@"true"];
  for (NSXMLElement *row in RDLKids(RDLKid(section, @"TableRows"), @"TableRow")) {
    [rows addObject:RDLUpgradeRow(row, @"TableCells", @"TableCell")];
    NSXMLElement *m = RDLStaticMember(repeat, keepWithGroup);
    RDLCarryVisibility(section, m);
    [members addObject:m];
  }
  return members;
}

// Outermost first, the detail rows at the bottom.
static NSArray<NSXMLElement *> *RDLTableGroupChain(NSArray<NSXMLElement *> *groups, NSUInteger index,
                                                    NSXMLElement *details, NSMutableArray *rows) {
  if (index >= [groups count]) {
    NSMutableArray *members = [NSMutableArray array];
    NSXMLElement *grouping = RDLKid(details, @"Grouping");
    NSXMLElement *sorting = RDLKid(details, @"Sorting");
    NSArray *detailRows = RDLKids(RDLKid(details, @"TableRows"), @"TableRow");
    for (NSXMLElement *row in detailRows) {
      [rows addObject:RDLUpgradeRow(row, @"TableCells", @"TableCell")];
      NSXMLElement *m = RDLNew(@"TablixMember");
      // Grouping and sorting go once, on the detail level's first row.
      if ([members count] == 0)
        RDLAddGroup(m, grouping, sorting);
      RDLCarryVisibility(details, m);
      [members addObject:m];
    }
    return members;
  }
  NSXMLElement *g = groups[index];
  NSXMLElement *member = RDLNew(@"TablixMember");
  RDLAddGroup(member, RDLKid(g, @"Grouping"), RDLKid(g, @"Sorting"));
  NSXMLElement *kids = RDLNew(@"TablixMembers");
  // KeepWithGroup: a header keeps with what follows, a footer with what came before.
  for (NSXMLElement *m in RDLTableSectionMembers(RDLKid(g, @"Header"), rows, @"After"))
    [kids addChild:m];
  for (NSXMLElement *m in RDLTableGroupChain(groups, index + 1, details, rows))
    [kids addChild:m];
  for (NSXMLElement *m in RDLTableSectionMembers(RDLKid(g, @"Footer"), rows, @"Before"))
    [kids addChild:m];
  [member addChild:kids];
  return @[ member ];
}

static void RDLUpgradeTable(NSXMLElement *table) {
  NSXMLElement *body = RDLNew(@"TablixBody");
  NSXMLElement *columns = RDLNew(@"TablixColumns");
  for (NSXMLElement *col in RDLKids(RDLKid(table, @"TableColumns"), @"TableColumn")) {
    NSXMLElement *out = RDLNew(@"TablixColumn");
    NSXMLElement *w = RDLKid(col, @"Width");
    if (w)
      [out addChild:RDLTake(w)];
    [columns addChild:out];
  }
  [body addChild:columns];

  NSMutableArray *rows = [NSMutableArray array];
  NSMutableArray *members = [NSMutableArray array];
  [members addObjectsFromArray:RDLTableSectionMembers(RDLKid(table, @"Header"), rows, @"After")];
  [members addObjectsFromArray:RDLTableGroupChain(RDLKids(RDLKid(table, @"TableGroups"), @"TableGroup"),
                                                   0, RDLKid(table, @"Details"), rows)];
  [members addObjectsFromArray:RDLTableSectionMembers(RDLKid(table, @"Footer"), rows, @"Before")];

  NSXMLElement *rowsEl = RDLNew(@"TablixRows");
  for (NSXMLElement *r in rows)
    [rowsEl addChild:r];
  [body addChild:rowsEl];

  NSXMLElement *rowHierarchy = RDLNew(@"TablixRowHierarchy");
  NSXMLElement *rowMembers = RDLNew(@"TablixMembers");
  for (NSXMLElement *m in members)
    [rowMembers addChild:m];
  [rowHierarchy addChild:rowMembers];

  // 2010 wants one column member per column; a table's are all static.
  NSXMLElement *colHierarchy = RDLNew(@"TablixColumnHierarchy");
  NSXMLElement *colMembers = RDLNew(@"TablixMembers");
  for (NSUInteger i = 0; i < [RDLElems(columns) count]; i++)
    [colMembers addChild:RDLNew(@"TablixMember")];
  [colHierarchy addChild:colMembers];

  for (NSString *gone in @[ @"TableColumns", @"Header", @"Details", @"Footer", @"TableGroups" ])
    [RDLKid(table, gone) detach];
  if (RDLKid(table, @"Width") == nil)
    [table addChild:RDLNewText(@"Width", RDLSumExtent(RDLElems(columns), @"Width"))];
  if (RDLKid(table, @"Height") == nil)
    [table addChild:RDLNewText(@"Height", RDLSumExtent(rows, @"Height"))];
  RDLFillDataSetName(table, RDLRootOf(table));
  [table addChild:body];
  [table addChild:colHierarchy];
  [table addChild:rowHierarchy];
  [table setName:@"Tablix"];
}

#pragma mark - Matrix

// 2005 lists groupings as siblings; 2010 nests them, the innermost being the leaf of the measure cell. Subtotals get body lines in RDLGiveEveryLeafItsOwnLine.
static NSXMLElement *RDLMatrixMember(NSXMLElement *grouping, NSString *dynamicName,
                                      NSString *sizeName, NSArray<NSXMLElement *> *nested) {
  NSXMLElement *dynamic = RDLKid(grouping, dynamicName);
  NSXMLElement *member = RDLNew(@"TablixMember");
  RDLAddGroup(member, RDLKid(dynamic, @"Grouping"), RDLKid(dynamic, @"Sorting"));
  NSXMLElement *size = RDLKid(grouping, sizeName);
  NSString *sizeText = size ? RDLTrimmed(size) : @"1in";
  NSXMLElement *header = RDLNew(@"TablixHeader");
  [header addChild:RDLNewText(@"Size", sizeText)];
  NSXMLElement *contents = RDLNew(@"CellContents");
  for (NSXMLElement *item in RDLElems(RDLKid(dynamic, @"ReportItems")))
    [contents addChild:RDLTake(item)];
  [header addChild:contents];
  [member addChild:header];
  if ([nested count]) {
    NSXMLElement *kids = RDLNew(@"TablixMembers");
    for (NSXMLElement *m in nested)
      [kids addChild:m];
    [member addChild:kids];
  }
  return member;
}

static NSArray<NSXMLElement *> *RDLMatrixAxis(NSArray<NSXMLElement *> *groupings, NSUInteger index,
                                               NSString *dynamicName, NSString *sizeName) {
  if (index >= [groupings count])
    return @[];
  NSXMLElement *grouping = groupings[index];
  NSArray *nested = RDLMatrixAxis(groupings, index + 1, dynamicName, sizeName);
  NSXMLElement *member = RDLMatrixMember(grouping, dynamicName, sizeName, nested);
  NSMutableArray *out = [NSMutableArray arrayWithObject:member];
  NSXMLElement *subtotal = RDLKid(RDLKid(grouping, dynamicName), @"Subtotal");
  if (subtotal != nil) {
    NSXMLElement *total = RDLNew(@"TablixMember");
    NSXMLElement *size = RDLKid(grouping, sizeName);
    NSXMLElement *header = RDLNew(@"TablixHeader");
    [header addChild:RDLNewText(@"Size", size ? RDLTrimmed(size) : @"1in")];
    NSXMLElement *contents = RDLNew(@"CellContents");
    for (NSXMLElement *item in RDLElems(RDLKid(subtotal, @"ReportItems")))
      [contents addChild:RDLTake(item)];
    [header addChild:contents];
    [total addChild:header];
    [total addChild:RDLNewText(@"KeepWithGroup", @"Before")];
    [out addObject:total];
  }
  return out;
}

static NSXMLElement *RDLMatrixHierarchy(NSXMLElement *matrix, NSString *hierarchyName,
                                         NSString *groupingsName, NSString *groupingName,
                                         NSString *dynamicName, NSString *sizeName) {
  NSXMLElement *hierarchy = RDLNew(hierarchyName);
  NSXMLElement *members = RDLNew(@"TablixMembers");
  for (NSXMLElement *m in RDLMatrixAxis(RDLKids(RDLKid(matrix, groupingsName), groupingName), 0,
                                         dynamicName, sizeName))
    [members addChild:m];
  [hierarchy addChild:members];
  return hierarchy;
}

static void RDLCollectNames(NSXMLElement *el, NSMutableSet<NSString *> *names) {
  NSString *name = [[el attributeForName:@"Name"] stringValue];
  if ([name length])
    [names addObject:name];
  for (NSXMLElement *kid in RDLElems(el))
    RDLCollectNames(kid, names);
}

// A report item's name must be unique in the report.
static NSXMLElement *RDLRenamedCopy(NSXMLElement *el, NSMutableSet<NSString *> *names) {
  NSXMLElement *copy = [el copy];
  NSMutableArray<NSXMLElement *> *pending = [NSMutableArray arrayWithObject:copy];
  while ([pending count]) {
    NSXMLElement *e = [pending lastObject];
    [pending removeLastObject];
    NSXMLNode *attribute = [e attributeForName:@"Name"];
    NSString *base = [attribute stringValue];
    if ([base length]) {
      NSString *name = base;
      for (NSUInteger n = 2; [names containsObject:name]; n++)
        name = [NSString stringWithFormat:@"%@_%lu", base, (unsigned long)n];
      [names addObject:name];
      [attribute setStringValue:name];
    }
    [pending addObjectsFromArray:RDLElems(e)];
  }
  return copy;
}

// Leaves: members with no members of their own.
static NSUInteger RDLLeafMemberCount(NSXMLElement *parent) {
  NSUInteger count = 0;
  for (NSXMLElement *member in RDLKids(RDLKid(parent, @"TablixMembers"), @"TablixMember")) {
    NSUInteger inner = RDLLeafMemberCount(member);
    count += inner > 0 ? inner : 1;
  }
  return count;
}

// 2005 subtotals reused the measure cell; each leaf gets a copy when there is one to copy, else the matrix is left as it is.
static void RDLGiveEveryLeafItsOwnLine(NSXMLElement *body, NSXMLElement *columnHierarchy,
                                        NSXMLElement *rowHierarchy, NSMutableSet<NSString *> *names) {
  NSXMLElement *columns = RDLKid(body, @"TablixColumns");
  NSXMLElement *rows = RDLKid(body, @"TablixRows");
  NSUInteger columnLeaves = RDLLeafMemberCount(columnHierarchy);
  NSArray<NSXMLElement *> *columnList = RDLKids(columns, @"TablixColumn");
  BOOL oneCellEach = YES;
  for (NSXMLElement *row in RDLKids(rows, @"TablixRow"))
    oneCellEach = oneCellEach && [RDLKids(RDLKid(row, @"TablixCells"), @"TablixCell") count] == 1;
  if ([columnList count] == 1 && columnLeaves > 1 && oneCellEach) {
    for (NSUInteger i = 1; i < columnLeaves; i++)
      [columns addChild:[columnList[0] copy]];
    for (NSXMLElement *row in RDLKids(rows, @"TablixRow")) {
      NSXMLElement *cells = RDLKid(row, @"TablixCells");
      NSXMLElement *measure = RDLKid(cells, @"TablixCell");
      for (NSUInteger i = 1; i < columnLeaves; i++)
        [cells addChild:RDLRenamedCopy(measure, names)];
    }
  }
  NSUInteger rowLeaves = RDLLeafMemberCount(rowHierarchy);
  NSArray<NSXMLElement *> *rowList = RDLKids(rows, @"TablixRow");
  if ([rowList count] == 1 && rowLeaves > 1) {
    for (NSUInteger i = 1; i < rowLeaves; i++)
      [rows addChild:RDLRenamedCopy(rowList[0], names)];
  }
}

static void RDLUpgradeMatrix(NSXMLElement *matrix) {
  NSMutableSet<NSString *> *names = [NSMutableSet set];
  RDLCollectNames(RDLRootOf(matrix), names);
  NSXMLElement *body = RDLNew(@"TablixBody");
  NSXMLElement *columns = RDLNew(@"TablixColumns");
  for (NSXMLElement *col in RDLKids(RDLKid(matrix, @"MatrixColumns"), @"MatrixColumn")) {
    NSXMLElement *out = RDLNew(@"TablixColumn");
    NSXMLElement *w = RDLKid(col, @"Width");
    if (w)
      [out addChild:RDLTake(w)];
    [columns addChild:out];
  }
  [body addChild:columns];
  NSXMLElement *rowsEl = RDLNew(@"TablixRows");
  for (NSXMLElement *row in RDLKids(RDLKid(matrix, @"MatrixRows"), @"MatrixRow"))
    [rowsEl addChild:RDLUpgradeRow(row, @"MatrixCells", @"MatrixCell")];
  [body addChild:rowsEl];

  NSXMLElement *colHierarchy = RDLMatrixHierarchy(matrix, @"TablixColumnHierarchy", @"ColumnGroupings",
                                                   @"ColumnGrouping", @"DynamicColumns", @"Height");
  NSXMLElement *rowHierarchy = RDLMatrixHierarchy(matrix, @"TablixRowHierarchy", @"RowGroupings",
                                                   @"RowGrouping", @"DynamicRows", @"Width");

  // <Corner><ReportItems>…  ->  the 2010 corner grid.
  NSXMLElement *corner = RDLKid(matrix, @"Corner");
  NSXMLElement *tablixCorner = nil;
  if (corner != nil) {
    NSXMLElement *contents = RDLNew(@"CellContents");
    for (NSXMLElement *item in RDLElems(RDLKid(corner, @"ReportItems")))
      [contents addChild:RDLTake(item)];
    NSXMLElement *cell = RDLNew(@"TablixCornerCell");
    [cell addChild:contents];
    NSXMLElement *cornerRow = RDLNew(@"TablixCornerRow");
    [cornerRow addChild:cell];
    NSXMLElement *cornerRows = RDLNew(@"TablixCornerRows");
    [cornerRows addChild:cornerRow];
    tablixCorner = RDLNew(@"TablixCorner");
    [tablixCorner addChild:cornerRows];
  }

  // Measured before the old elements go: the row-group headers are part of the width.
  NSString *width = nil, *height = nil;
  if (RDLKid(matrix, @"Width") == nil) {
    CGFloat body_ = [RDLSumExtent(RDLElems(columns), @"Width") doubleValue];
    CGFloat headers = [RDLSumExtent(RDLKids(RDLKid(matrix, @"RowGroupings"), @"RowGrouping"),
                                     @"Width") doubleValue];
    width = [NSString stringWithFormat:@"%.5gin", (double)(body_ + headers)];
  }
  if (RDLKid(matrix, @"Height") == nil)
    height = RDLSumExtent(RDLElems(rowsEl), @"Height");
  RDLFillDataSetName(matrix, RDLRootOf(matrix));

  // After measuring: the copies are not part of the 2005 drawn size.
  RDLGiveEveryLeafItsOwnLine(body, colHierarchy, rowHierarchy, names);

  for (NSString *gone in @[ @"MatrixColumns", @"MatrixRows", @"ColumnGroupings", @"RowGroupings", @"Corner" ])
    [RDLKid(matrix, gone) detach];
  if (width)
    [matrix addChild:RDLNewText(@"Width", width)];
  if (height)
    [matrix addChild:RDLNewText(@"Height", height)];
  if (tablixCorner)
    [matrix addChild:tablixCorner];
  [matrix addChild:body];
  [matrix addChild:colHierarchy];
  [matrix addChild:rowHierarchy];
  [matrix setName:@"Tablix"];
}

#pragma mark - Chart

// 2008 moved the chart type onto the series, groupings into ChartMembers and axes into a ChartArea: a rearrangement only.

// <CategoryGrouping><DynamicCategories><Grouping>… -> <ChartMember><Group>…
static NSXMLElement *RDLChartMemberFrom(NSXMLElement *grouping, NSString *dynamicName) {
  NSXMLElement *dynamic = RDLKid(grouping, dynamicName);
  if (dynamic == nil)
    return nil;
  NSXMLElement *member = RDLNew(@"ChartMember");
  RDLAddGroup(member, RDLKid(dynamic, @"Grouping"), RDLKid(dynamic, @"Sorting"));
  NSXMLElement *label = RDLKid(dynamic, @"Label");
  if (label)
    [member addChild:RDLNewText(@"Label", RDLTrimmed(label))];
  return member;
}

static NSXMLElement *RDLChartHierarchy(NSXMLElement *chart, NSString *hierarchyName,
                                        NSString *groupingsName, NSString *groupingName,
                                        NSString *dynamicName) {
  // Each grouping nests inside the one before it.
  NSXMLElement *members = RDLNew(@"ChartMembers");
  NSXMLElement *innermost = nil;
  for (NSXMLElement *g in RDLKids(RDLKid(chart, groupingsName), groupingName)) {
    NSXMLElement *m = RDLChartMemberFrom(g, dynamicName);
    if (m == nil)
      continue;
    if (innermost == nil) {
      [members addChild:m];
    } else {
      NSXMLElement *inside = RDLNew(@"ChartMembers");
      [inside addChild:m];
      [innermost addChild:inside];
    }
    innermost = m;
  }
  if ([RDLElems(members) count] == 0)
    return nil;
  NSXMLElement *hierarchy = RDLNew(hierarchyName);
  [hierarchy addChild:members];
  return hierarchy;
}

// <CategoryAxis><Axis>…  ->  <ChartAxis>… inside the ChartArea.
static NSXMLElement *RDLChartAxisFrom(NSXMLElement *chart, NSString *outerName) {
  NSXMLElement *axis = RDLKid(RDLKid(chart, outerName), @"Axis");
  NSXMLElement *out = RDLNew(@"ChartAxis");
  // ChartAxis@Name is required from 2008 on; a 2005 chart has one of each axis.
  [out addAttribute:[NSXMLNode attributeWithName:@"Name" stringValue:@"Primary"]];
  if (axis == nil)
    return out;
  NSXMLElement *visible = RDLKid(axis, @"Visible");
  if (visible && ![[RDLTrimmed(visible) lowercaseString] isEqualToString:@"true"])
    [out addChild:RDLNewText(@"Visible", @"False")];
  NSXMLElement *title = RDLKid(axis, @"Title");
  NSXMLElement *caption = RDLKid(title, @"Caption");
  if (caption) {
    NSXMLElement *axisTitle = RDLNew(@"ChartAxisTitle");
    [axisTitle addChild:RDLNewText(@"Caption", RDLTrimmed(caption))];
    // Center, Near and Far keep their names.
    NSXMLElement *titlePosition = RDLKid(title, @"Position");
    if ([RDLTrimmed(titlePosition) length])
      [axisTitle addChild:RDLNewText(@"Position", RDLTrimmed(titlePosition))];
    NSXMLElement *titleStyle = RDLKid(title, @"Style");
    if (titleStyle)
      [axisTitle addChild:[titleStyle copy]];
    [out addChild:axisTitle];
  }
  NSXMLElement *axisStyle = RDLKid(axis, @"Style");
  if (axisStyle)
    [out addChild:[axisStyle copy]];
  // A 2005 axis that said nothing had no gridlines; 2008 says whether they are enabled.
  NSXMLElement *major = RDLKid(axis, @"MajorGridLines");
  NSXMLElement *show = RDLKid(major, @"ShowGridLines");
  NSXMLElement *grid = RDLNew(@"ChartMajorGridLines");
  if (major == nil ||
      (show != nil && ![[RDLTrimmed(show) lowercaseString] isEqualToString:@"true"]))
    [grid addChild:RDLNewText(@"Enabled", @"False")];
  NSXMLElement *majorStyle = RDLKid(major, @"Style");
  if (majorStyle)
    [grid addChild:[majorStyle copy]];
  [out addChild:grid];
  // 2005's MinorInterval spaces the minor tick marks too.
  NSString *minorInterval = RDLTrimmed(RDLKid(axis, @"MinorInterval"));
  NSXMLElement *minor = RDLKid(axis, @"MinorGridLines");
  if ([[RDLTrimmed(RDLKid(minor, @"ShowGridLines")) lowercaseString] isEqualToString:@"true"]) {
    NSXMLElement *minorGrid = RDLNew(@"ChartMinorGridLines");
    [minorGrid addChild:RDLNewText(@"Enabled", @"True")];
    if ([minorInterval length])
      [minorGrid addChild:RDLNewText(@"Interval", minorInterval)];
    NSXMLElement *minorStyle = RDLKid(minor, @"Style");
    if (minorStyle)
      [minorGrid addChild:[minorStyle copy]];
    [out addChild:minorGrid];
  }
  // A 2005 axis has no tick marks unless it says; 2008's default is outside, so "None" is written out.
  NSString *ticks = RDLTrimmed(RDLKid(axis, @"MajorTickMarks"));
  NSXMLElement *marks = RDLNew(@"ChartMajorTickMarks");
  [marks addChild:[ticks length] ? RDLNewText(@"Type", ticks) : RDLNewText(@"Enabled", @"False")];
  [out addChild:marks];
  NSString *minorTicks = RDLTrimmed(RDLKid(axis, @"MinorTickMarks"));
  if ([minorTicks length] && [minorTicks caseInsensitiveCompare:@"None"] != NSOrderedSame) {
    NSXMLElement *minorMarks = RDLNew(@"ChartMinorTickMarks");
    [minorMarks addChild:RDLNewText(@"Enabled", @"True")];
    [minorMarks addChild:RDLNewText(@"Type", minorTicks)];
    if ([minorInterval length])
      [minorMarks addChild:RDLNewText(@"Interval", minorInterval)];
    [out addChild:minorMarks];
  }
  // 2005's Margin is a Boolean, false unless it says otherwise; 2008's is Auto.
  BOOL margin = [[RDLTrimmed(RDLKid(axis, @"Margin")) lowercaseString] isEqualToString:@"true"];
  [out addChild:RDLNewText(@"Margin", margin ? @"True" : @"False")];
  NSXMLElement *interval = RDLKid(axis, @"MajorInterval");
  if (interval)
    [out addChild:RDLNewText(@"Interval", RDLTrimmed(interval))];
  // 2005 calls the scale's ends Min and Max.
  NSDictionary<NSString *, NSString *> *renamed =
      @{@"Min" : @"Minimum", @"Max" : @"Maximum", @"Minimum" : @"Minimum", @"Maximum" : @"Maximum", @"Scalar" : @"Scalar"};
  for (NSString *name in @[ @"Min", @"Max", @"Minimum", @"Maximum", @"Scalar" ]) {
    NSXMLElement *e = RDLKid(axis, name);
    if (e && RDLKid(out, renamed[name]) == nil)
      [out addChild:RDLNewText(renamed[name], RDLTrimmed(e))];
  }
  return out;
}

// A 2008 document is upgraded too, and its charts must be left alone; judged by shape, as an unnamespaced file can carry either.
static BOOL RDLChartIsAlreadyUpgraded(NSXMLElement *chart) {
  return RDLKid(RDLKid(chart, @"ChartData"), @"ChartSeriesCollection") != nil ||
         RDLKid(chart, @"ChartAreas") != nil ||
         RDLKid(chart, @"ChartCategoryHierarchy") != nil ||
         RDLKid(chart, @"ChartSeriesHierarchy") != nil;
}

static void RDLUpgradeChart(NSXMLElement *chart) {
  if (RDLChartIsAlreadyUpgraded(chart)) {
    // A 2008 chart without DataSetName in a one-dataset report is as ambiguous as a 2005 one.
    RDLFillDataSetName(chart, RDLRootOf(chart));
    return;
  }
  NSString *type = RDLTrimmed(RDLKid(chart, @"Type"));
  NSString *subtype = RDLTrimmed(RDLKid(chart, @"Subtype"));

  NSXMLElement *categories = RDLChartHierarchy(chart, @"ChartCategoryHierarchy",
                                                @"CategoryGroupings", @"CategoryGrouping",
                                                @"DynamicCategories");
  NSXMLElement *seriesHierarchy = RDLChartHierarchy(chart, @"ChartSeriesHierarchy",
                                                     @"SeriesGroupings", @"SeriesGrouping",
                                                     @"DynamicSeries");

  // DataPoints/DataPoint/DataValues/DataValue/Value -> ChartSeriesCollection/ChartSeries/ChartDataPoints/ChartDataPoint/ChartDataPointValues/Y
  NSXMLElement *collection = RDLNew(@"ChartSeriesCollection");
  NSInteger index = 0;
  for (NSXMLElement *oldSeries in RDLKids(RDLKid(chart, @"ChartData"), @"ChartSeries")) {
    NSXMLElement *point = [RDLKids(RDLKid(oldSeries, @"DataPoints"), @"DataPoint") firstObject];
    NSXMLElement *dataValues = RDLKid(point, @"DataValues");
    NSXMLElement *outValues = RDLNew(@"ChartDataPointValues");
    // Unnamed values go by order: Y, then X (scatter, bubble), then Size; a stock's are high, low, [open,] close, as SSRS's chart control takes them.
    BOOL xy = [type isEqualToString:@"Scatter"] || [type isEqualToString:@"Bubble"];
    BOOL stock = [type isEqualToString:@"Stock"];
    NSArray<NSString *> *order = stock && [subtype isEqualToString:@"HighLowClose"] ? @[ @"High", @"Low", @"End" ]
                                 : stock                                          ? @[ @"High", @"Low", @"Start", @"End" ]
                                 : xy                                             ? @[ @"Y", @"X", @"Size" ]
                                                                                  : @[ @"Y" ];
    NSDictionary<NSString *, NSString *> *named = @{
      @"x" : @"X", @"y" : @"Y", @"size" : @"Size", @"high" : @"High", @"low" : @"Low",
      @"start" : @"Start", @"open" : @"Start", @"end" : @"End", @"close" : @"End"
    };
    NSUInteger unnamed = 0;
    for (NSXMLElement *dv in RDLKids(dataValues, @"DataValue")) {
      NSXMLElement *value = RDLKid(dv, @"Value");
      NSXMLElement *x = RDLKid(dv, @"X");
      if (x && RDLKid(outValues, @"X") == nil)
        [outValues addChild:RDLNewText(@"X", RDLTrimmed(x))];
      if (value == nil)
        continue;
      NSString *name = RDLTrimmed(RDLKid(dv, @"Name"));
      NSString *role = nil;
      if ([name length])
        role = named[[name lowercaseString]];
      while (role == nil && unnamed < [order count]) {
        NSString *next = order[unnamed++];
        if (RDLKid(outValues, next) == nil)
          role = next;
      }
      if (role && RDLKid(outValues, role) == nil)
        [outValues addChild:RDLNewText(role, RDLTrimmed(value))];
    }
    NSXMLElement *outPoint = RDLNew(@"ChartDataPoint");
    [outPoint addChild:outValues];
    // A 2005 point is filled by its BackgroundColor, ignoring Color; from 2008 its fill is its Color.
    NSXMLElement *pointStyle = RDLKid(point, @"Style");
    if (pointStyle) {
      NSXMLElement *style = [pointStyle copy];
      NSXMLElement *background = RDLKid(style, @"BackgroundColor");
      [RDLKid(style, @"Color") detach];
      if (background)
        [background setName:@"Color"];
      [outPoint addChild:style];
    }
    // Hidden unless it says Visible: an omitted Boolean is false.
    NSXMLElement *oldLabel = RDLKid(point, @"DataLabel");
    if (oldLabel != nil) {
      NSXMLElement *label = RDLNew(@"ChartDataLabel");
      NSXMLElement *labelVisible = RDLKid(oldLabel, @"Visible");
      BOOL shown = labelVisible != nil &&
                   [[RDLTrimmed(labelVisible) lowercaseString] isEqualToString:@"true"];
      [label addChild:RDLNewText(@"Visible", shown ? @"true" : @"false")];
      NSXMLElement *style = RDLKid(oldLabel, @"Style");
      if (style)
        [label addChild:[style copy]];
      NSXMLElement *value = RDLKid(oldLabel, @"Value");
      if ([RDLTrimmed(value) length])
        [label addChild:RDLNewText(@"Label", RDLTrimmed(value))];
      for (NSString *carry in @[ @"Position", @"Rotation" ]) {
        NSXMLElement *e = RDLKid(oldLabel, carry);
        if ([RDLTrimmed(e) length])
          [label addChild:RDLNewText(carry, RDLTrimmed(e))];
      }
      [outPoint addChild:label];
    }
    // A 2005 marker is None unless it names a Type, and not drawn without a Size.
    NSXMLElement *oldMarker = RDLKid(point, @"Marker");
    if (oldMarker != nil) {
      NSXMLElement *marker = RDLNew(@"ChartMarker");
      NSString *markerType = RDLTrimmed(RDLKid(oldMarker, @"Type"));
      NSString *markerSize = RDLTrimmed(RDLKid(oldMarker, @"Size"));
      [marker addChild:RDLNewText(@"Type", [markerType length] && [markerSize length] ? markerType : @"None")];
      if ([markerSize length])
        [marker addChild:RDLNewText(@"Size", markerSize)];
      NSXMLElement *markerStyle = RDLKid(oldMarker, @"Style");
      if (markerStyle)
        [marker addChild:[markerStyle copy]];
      [outPoint addChild:marker];
    }
    NSXMLElement *points = RDLNew(@"ChartDataPoints");
    [points addChild:outPoint];
    NSXMLElement *outSeries = RDLNew(@"ChartSeries");
    [outSeries addAttribute:[NSXMLNode attributeWithName:@"Name"
                                             stringValue:[NSString stringWithFormat:@"Series%ld",
                                                                                    (long)++index]]];
    [outSeries addChild:points];
    // A 2005 stock chart is a 2008 range chart.
    NSString *seriesType = stock ? @"Range" : type;
    NSString *seriesSubtype = !stock                                    ? subtype
                              : [subtype isEqualToString:@"Candlestick"] ? @"Candlestick"
                                                                         : @"Stock";
    if ([seriesType length])
      [outSeries addChild:RDLNewText(@"Type", seriesType)];
    if ([seriesSubtype length])
      [outSeries addChild:RDLNewText(@"Subtype", seriesSubtype)];
    [collection addChild:outSeries];
  }
  NSXMLElement *data = RDLNew(@"ChartData");
  [data addChild:collection];

  NSXMLElement *area = RDLNew(@"ChartArea");
  NSXMLElement *catAxes = RDLNew(@"ChartCategoryAxes");
  [catAxes addChild:RDLChartAxisFrom(chart, @"CategoryAxis")];
  NSXMLElement *valAxes = RDLNew(@"ChartValueAxes");
  [valAxes addChild:RDLChartAxisFrom(chart, @"ValueAxis")];
  [area addChild:catAxes];
  [area addChild:valAxes];
  NSXMLElement *areas = RDLNew(@"ChartAreas");
  [areas addChild:area];

  NSXMLElement *legends = RDLNew(@"ChartLegends");
  NSXMLElement *oldLegend = RDLKid(chart, @"Legend");
  NSXMLElement *legend = RDLNew(@"ChartLegend");
  NSXMLElement *visible = RDLKid(oldLegend, @"Visible");
  if (oldLegend == nil || (visible && ![[RDLTrimmed(visible) lowercaseString] isEqualToString:@"true"]))
    [legend addChild:RDLNewText(@"Hidden", @"true")];
  NSXMLElement *position = RDLKid(oldLegend, @"Position");
  if (position)
    [legend addChild:RDLNewText(@"Position", RDLTrimmed(position))];
  if (oldLegend != nil) {
    // 2005's Table is 2008's AutoTable; Column was 2005's default and is not 2008's.
    NSString *layout = RDLTrimmed(RDLKid(oldLegend, @"Layout"));
    [legend addChild:RDLNewText(@"Layout", [layout isEqualToString:@"Table"] ? @"AutoTable"
                                            : [layout length]                 ? layout
                                                                              : @"Column")];
    NSXMLElement *legendStyle = RDLKid(oldLegend, @"Style");
    if (legendStyle)
      [legend addChild:[legendStyle copy]];
  }
  [legends addChild:legend];

  NSXMLElement *titles = nil;
  NSXMLElement *caption = RDLKid(RDLKid(chart, @"Title"), @"Caption");
  if (caption) {
    NSXMLElement *title = RDLNew(@"ChartTitle");
    [title addChild:RDLNewText(@"Caption", RDLTrimmed(caption))];
    // A 2005 chart title's Position is ignored, as the spec says; its Style is not.
    NSXMLElement *titleStyle = RDLKid(RDLKid(chart, @"Title"), @"Style");
    if (titleStyle)
      [title addChild:[titleStyle copy]];
    titles = RDLNew(@"ChartTitles");
    [titles addChild:title];
  }

  RDLFillDataSetName(chart, RDLRootOf(chart));
  for (NSString *gone in @[ @"Type", @"Subtype", @"ChartData", @"CategoryGroupings",
                            @"SeriesGroupings", @"CategoryAxis", @"ValueAxis", @"Legend",
                            @"Title", @"PlotArea", @"ThreeDProperties", @"PointWidth" ])
    [RDLKid(chart, gone) detach];
  if (categories)
    [chart addChild:categories];
  if (seriesHierarchy)
    [chart addChild:seriesHierarchy];
  [chart addChild:data];
  [chart addChild:areas];
  [chart addChild:legends];
  if (titles)
    [chart addChild:titles];
}

#pragma mark - Renamed elements

static void RDLUpgradeSpellings(NSXMLElement *el) {
  NSString *name = RDLLN(el);
  if ([name isEqualToString:@"NoRows"]) {
    [el setName:@"NoRowsMessage"];
  } else if ([name isEqualToString:@"PageBreakAtStart"] || [name isEqualToString:@"PageBreakAtEnd"]) {
    // 2005 had a boolean per end; 2010 has one element naming the location.
    BOOL atStart = [name isEqualToString:@"PageBreakAtStart"];
    BOOL on = [[RDLTrimmed(el) lowercaseString] isEqualToString:@"true"];
    NSXMLElement *parent = (NSXMLElement *)[el parent];
    NSXMLElement *existing = RDLKid(parent, @"PageBreak");
    [el detach];
    if (!on)
      return;
    NSString *want = atStart ? @"Start" : @"End";
    if (existing != nil) {
      NSXMLElement *loc = RDLKid(existing, @"BreakLocation");
      if (loc && ![[RDLTrimmed(loc) lowercaseString] isEqualToString:[want lowercaseString]])
        [loc setStringValue:@"StartAndEnd"];
      return;
    }
    NSXMLElement *pb = RDLNew(@"PageBreak");
    [pb addChild:RDLNewText(@"BreakLocation", want)];
    [parent addChild:pb];
  }
}

#pragma mark - Page setup

// Without this every upgraded report lays out onto a zero-sized page.
static void RDLUpgradePage(NSXMLElement *root) {
  NSArray *moves = @[
    @"PageWidth", @"PageHeight", @"TopMargin", @"BottomMargin", @"LeftMargin", @"RightMargin",
    @"Columns", @"ColumnSpacing", @"PageHeader", @"PageFooter", @"InteractiveHeight",
    @"InteractiveWidth"
  ];
  NSMutableArray *found = [NSMutableArray array];
  for (NSString *name in moves) {
    NSXMLElement *e = RDLKid(root, name);
    if (e)
      [found addObject:e];
  }
  if ([found count] == 0)
    return;
  NSXMLElement *page = RDLKid(root, @"Page");
  if (page == nil) {
    page = RDLNew(@"Page");
    [root addChild:page];
  }
  for (NSXMLElement *e in found)
    [page addChild:RDLTake(e)];
}

// 2005 allowed <Action> directly on an item; 2008 wraps it in <ActionInfo><Actions>.
static void RDLUpgradeAction(NSXMLElement *el) {
  if ([RDLLN(el) isEqualToString:@"Actions"])
    return;  // an Action here is already where it belongs
  NSXMLElement *action = RDLKid(el, @"Action");
  if (action == nil || RDLKid(el, @"ActionInfo") != nil)
    return;
  NSXMLElement *info = RDLNew(@"ActionInfo");
  NSXMLElement *actions = RDLNew(@"Actions");
  [actions addChild:RDLTake(action)];
  [info addChild:actions];
  [el addChild:info];
}

#pragma mark - List

// A List is a one-column Tablix with a Rectangle in its single cell, as SSRS makes it; its <Sorting> sits beside the grouping.
static void RDLUpgradeList(NSXMLElement *list) {
  NSString *name = [[list attributeForName:@"Name"] stringValue] ?: @"List";
  NSString *width = RDLTrimmed(RDLKid(list, @"Width"));
  NSString *height = RDLTrimmed(RDLKid(list, @"Height"));

  NSXMLElement *rect = RDLNew(@"Rectangle");
  [rect addAttribute:[NSXMLNode attributeWithName:@"Name"
                                      stringValue:[name stringByAppendingString:@"_Contents"]]];
  NSXMLElement *items = RDLKid(list, @"ReportItems");
  [rect addChild:items ? RDLTake(items) : RDLNew(@"ReportItems")];
  if ([width length])
    [rect addChild:RDLNewText(@"Width", width)];
  if ([height length])
    [rect addChild:RDLNewText(@"Height", height)];

  NSXMLElement *contents = RDLNew(@"CellContents");
  [contents addChild:rect];
  NSXMLElement *cell = RDLNew(@"TablixCell");
  [cell addChild:contents];
  NSXMLElement *cells = RDLNew(@"TablixCells");
  [cells addChild:cell];
  NSXMLElement *row = RDLNew(@"TablixRow");
  // An unstated height falls back to one line rather than to zero.
  [row addChild:RDLNewText(@"Height", [height length] ? height : @"0.28in")];
  [row addChild:cells];
  NSXMLElement *rows = RDLNew(@"TablixRows");
  [rows addChild:row];

  NSXMLElement *column = RDLNew(@"TablixColumn");
  [column addChild:RDLNewText(@"Width", [width length] ? width : @"1in")];
  NSXMLElement *columns = RDLNew(@"TablixColumns");
  [columns addChild:column];

  NSXMLElement *body = RDLNew(@"TablixBody");
  [body addChild:columns];
  [body addChild:rows];

  // One rectangle per group, or per row when it groups by nothing.
  NSXMLElement *grouping = RDLKid(list, @"Grouping");
  NSXMLElement *group = RDLNew(@"Group");
  NSString *groupName = [[grouping attributeForName:@"Name"] stringValue];
  [group addAttribute:[NSXMLNode attributeWithName:@"Name"
                                       stringValue:[groupName length]
                                                       ? groupName
                                                       : [name stringByAppendingString:@"_Details"]]];
  NSXMLElement *exprs = RDLKid(grouping, @"GroupExpressions");
  if (exprs)
    [group addChild:RDLTake(exprs)];
  NSXMLElement *member = RDLNew(@"TablixMember");
  [member addChild:group];
  NSXMLElement *rowMembers = RDLNew(@"TablixMembers");
  [rowMembers addChild:member];
  NSXMLElement *rowHierarchy = RDLNew(@"TablixRowHierarchy");
  [rowHierarchy addChild:rowMembers];

  NSXMLElement *colMembers = RDLNew(@"TablixMembers");
  [colMembers addChild:RDLNew(@"TablixMember")];
  NSXMLElement *colHierarchy = RDLNew(@"TablixColumnHierarchy");
  [colHierarchy addChild:colMembers];

  NSXMLElement *sorts = RDLSortExpressionsFrom(RDLKid(list, @"Sorting"));
  for (NSString *gone in @[ @"Grouping", @"Sorting" ])
    [RDLKid(list, gone) detach];
  RDLFillDataSetName(list, RDLRootOf(list));
  [list addChild:body];
  [list addChild:colHierarchy];
  [list addChild:rowHierarchy];
  if (sorts)
    [list addChild:sorts];
  [list setName:@"Tablix"];
}

// A file with a List is 2005-shaped whatever it claims.
static void RDLUpgradeLists(NSXMLElement *el) {
  for (NSXMLElement *child in RDLElems(el))
    RDLUpgradeLists(child);
  if ([RDLLN(el) isEqualToString:@"List"])
    RDLUpgradeList(el);
}

#pragma mark - Style values

// None of lr-tb, tb-rl, rl-tb is valid later, so these run for every document whatever it declares.
static void RDLUpgradeStyleValues(NSXMLElement *el) {
  if ([RDLLN(el) isEqualToString:@"Style"]) {
    NSXMLElement *mode = RDLKid(el, @"WritingMode");
    NSString *old = [RDLTrimmed(mode) lowercaseString];
    if ([old isEqualToString:@"lr-tb"]) {
      [mode setStringValue:@"Horizontal"];
    } else if ([old isEqualToString:@"tb-rl"]) {
      [mode setStringValue:@"Vertical"];
    } else if ([old isEqualToString:@"rl-tb"]) {
      [mode setStringValue:@"Horizontal"];
      if (RDLKid(el, @"Direction") == nil)
        [el addChild:RDLNewText(@"Direction", @"RTL")];
    }
  }
  for (NSXMLElement *child in RDLElems(el))
    RDLUpgradeStyleValues(child);
}

#pragma mark - The walk

static void RDLUpgradeElement(NSXMLElement *el) {
  // Depth first: inner tables are converted before the outer one moves them.
  for (NSXMLElement *child in RDLElems(el))
    RDLUpgradeElement(child);

  RDLUpgradeAction(el);
  NSString *name = RDLLN(el);
  if ([name isEqualToString:@"Style"])
    RDLUpgradeBorders(el);
  else if ([name isEqualToString:@"Table"])
    RDLUpgradeTable(el);
  else if ([name isEqualToString:@"Matrix"])
    RDLUpgradeMatrix(el);
  else if ([name isEqualToString:@"Chart"])
    RDLUpgradeChart(el);
  else
    RDLUpgradeSpellings(el);
}

void RDLMigrate2005To2008(NSXMLElement *root) {
  RDLUpgradeElement(root);
  RDLUpgradeLists(root);
  RDLUpgradePage(root);
  RDLUpgradeStyleValues(root);
  // 2005 put the report's name in an attribute on <Report>; later schemas have none.
  NSString *name = [[root attributeForName:@"Name"] stringValue];
  if ([name length] && RDLKid(root, @"ReportName") == nil)
    [root insertChild:RDLNewText(@"ReportName", name) atIndex:0];
}
