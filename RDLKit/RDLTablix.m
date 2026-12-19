/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLReport.h"
#import "RDLCode.h"
#import "RDLReportInternal.h"

@implementation RDLTablixColumn
@end

@implementation RDLTablixCell
- (instancetype)init {
  self = [super init];
  if (self) {
    _colSpan = 1;
    _rowSpan = 1;
  }
  return self;
}
@end

@implementation RDLTablixRow
- (instancetype)init {
  self = [super init];
  if (self) {
    _cells = [NSMutableArray array];
    _height = 0.28;
  }
  return self;
}
@end

@implementation RDLTablixBody
- (instancetype)init {
  self = [super init];
  if (self) {
    _columns = [NSMutableArray array];
    _rows = [NSMutableArray array];
  }
  return self;
}
@end

@implementation RDLVariable
@end

@implementation RDLTablixMember
- (instancetype)init {
  self = [super init];
  if (self) {
    _members = [NSMutableArray array];
    _variables = [NSMutableArray array];
    _groupExpressions = [NSMutableArray array];
    _sortExpressions = [NSMutableArray array];
    _filters = [NSMutableArray array];
    _keepWithGroup = RDLKeepWithGroupNone;
  }
  return self;
}

- (NSArray<RDLTablixMember *> *)leafMembers {
  return [self.members count] ? [RDLTablixMember leafMembersOf:self.members] : @[ self ];
}

+ (NSArray<RDLTablixMember *> *)leafMembersOf:(NSArray<RDLTablixMember *> *)members {
  NSMutableArray<RDLTablixMember *> *leaves = [NSMutableArray array];
  for (RDLTablixMember *m in members)
    [leaves addObjectsFromArray:[m leafMembers]];
  return leaves;
}
@end

@implementation RDLFilter
- (instancetype)init {
  self = [super init];
  if (self) {
    _values = [NSMutableArray array];
    _oper = RDLFilterOperatorEqual;
  }
  return self;
}
@end

@implementation RDLSortExpression
- (instancetype)init {
  self = [super init];
  if (self) {
    _direction = RDLSortDirectionAscending;
  }
  return self;
}
@end

@implementation RDLTablixHeader
@end


@implementation RDLTablixHierarchy
- (instancetype)init {
  self = [super init];
  if (self) {
    _members = [NSMutableArray array];
  }
  return self;
}

- (NSArray<RDLTablixMember *> *)leafMembers {
  return [RDLTablixMember leafMembersOf:self.members];
}

// Counting on from `*start`; NO when it is not among them.
static BOOL RDLFindMember(NSArray<RDLTablixMember *> *members, RDLTablixMember *target, NSUInteger *start,
                          NSMutableArray<RDLTablixMember *> *path, NSRange *range) {
  for (RDLTablixMember *m in members) {
    NSUInteger count = [[m leafMembers] count];
    [path addObject:m];
    if (m == target) {
      *range = NSMakeRange(*start, count);
      return YES;
    }
    NSUInteger inner = *start;
    if (RDLFindMember(m.members, target, &inner, path, range))
      return YES;
    [path removeLastObject];
    *start += count;
  }
  return NO;
}

- (NSRange)leafRangeOfMember:(RDLTablixMember *)member {
  NSUInteger start = 0;
  NSRange range = NSMakeRange(NSNotFound, 0);
  RDLFindMember(self.members, member, &start, [NSMutableArray array], &range);
  return range;
}

- (NSArray<RDLTablixMember *> *)pathToMember:(RDLTablixMember *)member {
  NSUInteger start = 0;
  NSRange range = NSMakeRange(NSNotFound, 0);
  NSMutableArray<RDLTablixMember *> *path = [NSMutableArray array];
  return RDLFindMember(self.members, member, &start, path, &range) ? path : nil;
}

static BOOL RDLFindLeaf(NSArray<RDLTablixMember *> *members, NSUInteger *remaining,
                        NSMutableArray<RDLTablixMember *> *path) {
  for (RDLTablixMember *m in members) {
    NSUInteger count = [[m leafMembers] count];
    if (*remaining >= count) {
      *remaining -= count;
      continue;
    }
    [path addObject:m];
    return [m.members count] == 0 || RDLFindLeaf(m.members, remaining, path);
  }
  return NO;
}

- (NSArray<RDLTablixMember *> *)pathToLeaf:(NSUInteger)leaf {
  NSUInteger remaining = leaf;
  NSMutableArray<RDLTablixMember *> *path = [NSMutableArray array];
  return RDLFindLeaf(self.members, &remaining, path) ? path : nil;
}

static void RDLCollectHeaderLevels(NSArray<RDLTablixMember *> *members, NSUInteger level,
                                   NSMutableArray<NSNumber *> *sizes) {
  for (RDLTablixMember *m in members) {
    NSUInteger inner = level;
    if (m.header != nil) {
      while ([sizes count] <= level)
        [sizes addObject:@0];
      sizes[level] = @(MAX([sizes[level] doubleValue], m.header.size));
      inner = level + 1;
    }
    RDLCollectHeaderLevels(m.members, inner, sizes);
  }
}

- (NSArray<NSNumber *> *)headerLevelSizes {
  NSMutableArray<NSNumber *> *sizes = [NSMutableArray array];
  RDLCollectHeaderLevels(self.members, 0, sizes);
  return sizes;
}

- (NSUInteger)headerLevelOfMember:(RDLTablixMember *)member {
  NSArray<RDLTablixMember *> *path = [self pathToMember:member];
  if (path == nil)
    return NSNotFound;
  NSUInteger level = 0;
  for (NSUInteger i = 0; i + 1 < [path count]; i++)
    if (path[i].header != nil)
      level += 1;
  return level;
}

- (RDLTablixMember *)memberWithHeaderAtLevel:(NSUInteger)level onPathToLeaf:(NSUInteger)leaf {
  NSUInteger at = 0;
  for (RDLTablixMember *m in [self pathToLeaf:leaf]) {
    if (m.header == nil)
      continue;
    if (at == level)
      return m;
    at += 1;
  }
  return nil;
}
@end

// -rdlGroupMemberForField: builds headers this wide; the fit calculation must agree.
static const CGFloat kRDLGroupHeaderWidth = 1.2;

@implementation RDLTablixColumnSpec
+ (instancetype)columnWithHeader:(NSString *)header value:(NSString *)value width:(CGFloat)width {
  RDLTablixColumnSpec *spec = [[self alloc] init];
  spec.header = header;
  spec.value = value;
  spec.width = width;
  return spec;
}

- (id)copyWithZone:(NSZone *)zone {
  RDLTablixColumnSpec *c = [[[self class] allocWithZone:zone] init];
  c.header = _header;
  c.value = _value;
  c.width = _width;
  c.align = _align;
  c.aggregate = _aggregate;
  c.kind = _kind;
  c.report = _report;
  return c;
}

- (NSString *)field {
  return [RDLValue fieldReadBySource:_value];
}
@end

@implementation RDLTablix {
  CGFloat _stashHeaderH;
  CGFloat _stashRowH;
}

- (instancetype)init {
  self = [super init];
  if (self) {
    _stashHeaderH = 0.3;
    _stashRowH = 0.28;
    _cornerRows = [NSMutableArray array];
  }
  return self;
}

- (NSString *)rdlElementName {
  return @"Tablix";
}

- (BOOL)rdlIsMatrix {
  return [[self rdlEffectiveColumnGroups] count] > 0 && [[self rdlEffectiveRowGroups] count] > 0;
}

- (CGFloat)headerHeight {
  if ([self rdlIsMatrix]) {
    RDLTablixHeader *h = self.columnHierarchy.members.firstObject.header;
    return h ? h.size : _stashHeaderH;
  }
  if ([_tablixBody.rows count])
    return _tablixBody.rows[0].height;
  return _stashHeaderH;
}

- (void)setHeaderHeight:(CGFloat)h {
  _stashHeaderH = h;
  if ([self rdlIsMatrix]) {
    RDLTablixHeader *hd = self.columnHierarchy.members.firstObject.header;
    if (hd)
      hd.size = h;
    return;
  }
  if ([_tablixBody.rows count])
    _tablixBody.rows[0].height = h;
}

- (CGFloat)rowHeight {
  if ([self rdlIsMatrix])
    return [_tablixBody.rows count] ? _tablixBody.rows[0].height : _stashRowH;
  if ([_tablixBody.rows count] > 1)
    return _tablixBody.rows[1].height;
  return _stashRowH;
}

- (void)setRowHeight:(CGFloat)h {
  _stashRowH = h;
  if ([self rdlIsMatrix]) {
    if ([_tablixBody.rows count])
      _tablixBody.rows[0].height = h;
    return;
  }
  if ([_tablixBody.rows count] > 1)
    _tablixBody.rows[1].height = h;
}

- (CGFloat)rdlRowHeaderWidthForGroupCount:(NSUInteger)count {
  return count * kRDLGroupHeaderWidth;
}

// Bounded by what is left of the body to its right; zero means unconstrained.
- (CGFloat)rdlAvailableWidth {
  CGFloat avail = self.width;
  RDLReport *report = self.report;
  if (report != nil && report.width > 0) {
    CGFloat toEdge = report.width - self.left;
    if (avail <= 0 || avail > toEdge)
      avail = toEdge;
  }
  return avail;
}

// The row-header column grouping adds is taken proportionally out of the columns, so the tablix still ends where it did.
// Written back to columnSpecs, which the next rebuild reads.
- (NSArray<RDLTablixColumnSpec *> *)rdlSpecsFittingWidth:(NSArray<RDLTablixColumnSpec *> *)specs {
  NSArray *rowGroups = [self rdlEffectiveRowGroups];
  if ([rowGroups count] == 0 || [self.columnGroups count] || [specs count] == 0)
    return specs; // no row header, or a matrix, which uses one measure column
  CGFloat avail = [self rdlAvailableWidth];
  CGFloat headerW = [self rdlRowHeaderWidthForGroupCount:[rowGroups count]];
  if (avail <= headerW)
    return specs; // nothing sensible left to divide up
  CGFloat total = 0;
  for (RDLTablixColumnSpec *c in specs)
    total += MAX(c.width, 0);
  CGFloat target = avail - headerW;
  if (total <= target + 1e-6)
    return specs; // already fits
  CGFloat scale = target / total;
  // The frame must shrink too, or a tablix wider than the page still hangs off the canvas.
  self.width = avail;
  NSMutableArray *out = [NSMutableArray arrayWithCapacity:[specs count]];
  for (RDLTablixColumnSpec *c in specs) {
    RDLTablixColumnSpec *m = [c copy];
    m.width = MAX(c.width, 0) * scale;
    [out addObject:m];
  }
  _columnSpecs = [out copy];
  return out;
}

// The two-group scaffolding's names ("" and "2", "F" and "F2"), so older reports round-trip unchanged.
static NSString *RDLGroupSuffix(NSUInteger index) {
  return index == 0 ? @"" : [NSString stringWithFormat:@"%lu", (unsigned long)(index + 1)];
}

static NSString *RDLGroupPrefix(NSUInteger index) {
  return index == 0 ? @"F" : [NSString stringWithFormat:@"F%lu", (unsigned long)(index + 1)];
}

#pragma mark - Groups

// An empty name would be a group on no field, which RDL has no meaning for.
- (NSArray<NSString *> *)rdlEffectiveColumnGroups {
  NSMutableArray *out = [NSMutableArray array];
  for (NSString *field in _columnGroups)
    if ([field length])
      [out addObject:field];
  return out;
}

- (NSArray<NSString *> *)rdlEffectiveRowGroups {
  NSMutableArray *out = [NSMutableArray array];
  for (NSString *field in _rowGroups)
    if ([field length])
      [out addObject:field];
  return out;
}


- (NSArray<NSNumber *> *)rowHeaderColumnWidths {
  return [self.rowHierarchy headerLevelSizes] ?: @[];
}

- (NSArray<NSNumber *> *)columnHeaderRowHeights {
  return [self.columnHierarchy headerLevelSizes] ?: @[];
}

- (void)rebuildTablix {
  NSArray *specs = _columnSpecs ?: @[];
  [self rdlBuildTable:[self rdlSpecsFittingWidth:specs]
          headerHeight:self.headerHeight
             rowHeight:self.rowHeight];
}

// A span of 0 or 1 is itself.
static NSUInteger RDLSpanOf(NSInteger span) {
  return span > 1 ? (NSUInteger)span : 1;
}

static BOOL RDLFindCellInRows(NSArray<NSArray<RDLTablixCell *> *> *rows, RDLTablixCell *cell,
                              NSUInteger *row, NSUInteger *column) {
  for (NSUInteger r = 0; cell != nil && r < [rows count]; r++) {
    NSUInteger at = [rows[r] indexOfObjectIdenticalTo:cell];
    if (at == NSNotFound)
      continue;
    if (row)
      *row = r;
    if (column)
      *column = at;
    return YES;
  }
  return NO;
}

- (BOOL)getRow:(NSUInteger *)row column:(NSUInteger *)column ofCell:(RDLTablixCell *)cell {
  return RDLFindCellInRows([self.tablixBody.rows valueForKey:@"cells"], cell, row, column);
}

- (BOOL)getCornerRow:(NSUInteger *)row column:(NSUInteger *)column ofCell:(RDLTablixCell *)cell {
  return RDLFindCellInRows(self.cornerRows, cell, row, column);
}

- (RDLTablixCell *)cellCoveringRow:(NSUInteger)row
                            column:(NSUInteger)column
                         originRow:(NSUInteger *)originRow
                      originColumn:(NSUInteger *)originColumn {
  NSArray<RDLTablixRow *> *rows = self.tablixBody.rows;
  if (row >= [rows count] || column >= [rows[row].cells count])
    return nil;
  NSUInteger foundRow = row, foundColumn = column;
  for (NSUInteger r = 0; r <= row; r++) {
    NSArray<RDLTablixCell *> *cells = rows[r].cells;
    for (NSUInteger c = 0; c <= column && c < [cells count]; c++) {
      if (r == row && c == column)
        continue;
      RDLTablixCell *cell = cells[c];
      NSUInteger down = RDLSpanOf(cell.rowSpan), across = RDLSpanOf(cell.colSpan);
      if ((down > 1 || across > 1) && r + down > row && c + across > column) {
        foundRow = r;
        foundColumn = c;
      }
    }
  }
  if (originRow)
    *originRow = foundRow;
  if (originColumn)
    *originColumn = foundColumn;
  return rows[foundRow].cells[foundColumn];
}

- (NSArray<NSString *> *)structuralProblems {
  NSMutableArray<NSString *> *problems = [NSMutableArray array];
  NSArray<RDLTablixRow *> *rows = self.tablixBody.rows;
  NSUInteger columns = [self.tablixBody.columns count];
  if ([rows count] == 0)
    [problems addObject:@"the body has no rows"];
  if (columns == 0)
    [problems addObject:@"the body has no columns"];
  // An empty hierarchy is made up of one static member per row or column, so it cannot disagree with the body.
  NSUInteger rowLeaves = [[self.rowHierarchy leafMembers] count];
  if ([self.rowHierarchy.members count] && rowLeaves != [rows count])
    [problems addObject:[NSString stringWithFormat:@"the row hierarchy has %lu leaf members for %lu body rows",
                                                   (unsigned long)rowLeaves, (unsigned long)[rows count]]];
  NSUInteger columnLeaves = [[self.columnHierarchy leafMembers] count];
  if ([self.columnHierarchy.members count] && columnLeaves != columns)
    [problems addObject:[NSString stringWithFormat:@"the column hierarchy has %lu leaf members for %lu body columns",
                                                   (unsigned long)columnLeaves, (unsigned long)columns]];
  for (NSUInteger r = 0; r < [rows count]; r++) {
    NSArray<RDLTablixCell *> *cells = rows[r].cells;
    if ([cells count] != columns)
      [problems addObject:[NSString stringWithFormat:@"body row %lu has %lu cells for %lu columns", (unsigned long)r,
                                                     (unsigned long)[cells count], (unsigned long)columns]];
    for (NSUInteger c = 0; c < [cells count]; c++) {
      RDLTablixCell *cell = cells[c];
      NSUInteger down = RDLSpanOf(cell.rowSpan), across = RDLSpanOf(cell.colSpan);
      if (down == 1 && across == 1)
        continue;
      if (r + down > [rows count] || c + across > columns) {
        [problems addObject:[NSString stringWithFormat:@"the cell at body row %lu, column %lu spans past the body",
                                                       (unsigned long)r, (unsigned long)c]];
        continue;
      }
      for (NSUInteger rr = r; rr < r + down; rr++)
        for (NSUInteger cc = c; cc < c + across; cc++) {
          if (rr == r && cc == c)
            continue;
          RDLTablixCell *covered = cc < [rows[rr].cells count] ? rows[rr].cells[cc] : nil;
          if (covered.item != nil || RDLSpanOf(covered.rowSpan) > 1 || RDLSpanOf(covered.colSpan) > 1)
            [problems addObject:[NSString stringWithFormat:@"body row %lu, column %lu is under the span of the cell at "
                                                           @"row %lu, column %lu but is not empty",
                                                           (unsigned long)rr, (unsigned long)cc, (unsigned long)r,
                                                           (unsigned long)c]];
        }
    }
  }
  return problems;
}


- (RDLTablixRow *)rdlAggregateRow:(NSArray<RDLTablixColumnSpec *> *)specs
                             label:(NSString *)label
                            prefix:(NSString *)prefix
                            height:(CGFloat)h
                      fallbackField:(NSString *)fallbackField {
  RDLTablixRow *row = [[RDLTablixRow alloc] init];
  row.height = h;
  NSInteger n = (NSInteger)[specs count];
  BOOL anyExplicit = NO;
  for (RDLTablixColumnSpec *s in specs)
    if ([s.aggregate length] && [s.field length])
      anyExplicit = YES;
  for (NSInteger i = 0; i < n; i++) {
    RDLTablixColumnSpec *s = specs[(NSUInteger)i];
    RDLTextbox *t = [[RDLTextbox alloc] init];
    t.name = [NSString stringWithFormat:@"%@%@%ld", self.name ?: @"T", prefix, (long)i];
    t.style.fontWeight = RDLFontWeightBold;
    t.style.borderTop = [RDLBorder solidColor:@"#1a1916"];
    t.style.borderTop.width = [RDLLength points:0.5];
    if (s.align != RDLTextAlignUnspecified)
      t.style.textAlign = s.align;
    NSString *agg = nil;
    if (anyExplicit) {
      if ([s.aggregate length] && [s.field length])
        agg = [RDLValue sourceAggregating:s.aggregate field:s.field];
    } else if (i == n - 1 && [fallbackField length]) {
      agg = [RDLValue sourceAggregating:@"Sum" field:fallbackField];
    }
    if (agg) {
      t.value = [RDLValue valueWithSource:agg];
    } else if (i == 0) {
      t.value = [RDLValue valueWithSource:label];
      t.style.fontStyle = RDLFontStyleItalic;
      t.style.color = @"#5c574e";
    }
    RDLTablixCell *c = [[RDLTablixCell alloc] init];
    c.item = t;
    [row.cells addObject:c];
  }
  return row;
}

// Mapped onto TablixColumnHierarchy the way Report Builder does.
- (void)rdlBuildMatrix:(NSArray<RDLTablixColumnSpec *> *)cols headerHeight:(CGFloat)hh rowHeight:(CGFloat)rh {
  RDLTablixColumnSpec *m = cols.firstObject;
  CGFloat cw = m.width;
  if (cw <= 0)
    cw = 1.5;
  NSString *val = m.value ?: @"";
  NSString *field = m.field;
  NSString *agg = [m.aggregate length] ? m.aggregate : @"Sum";
  NSString *cellValue = [RDLValue sourceAggregating:agg field:field] ?: val;

  RDLTablixBody *body = [[RDLTablixBody alloc] init];
  RDLTablixColumn *tc = [[RDLTablixColumn alloc] init];
  tc.width = cw;
  [body.columns addObject:tc];
  RDLTablixRow *data = [[RDLTablixRow alloc] init];
  data.height = rh;
  RDLTextbox *cell = [[RDLTextbox alloc] init];
  cell.name = [NSString stringWithFormat:@"%@Cell", self.name ?: @"T"];
  cell.value = [RDLValue valueWithSource:cellValue];
  cell.style.textAlign = m.align != RDLTextAlignUnspecified ? m.align : RDLTextAlignRight;
  RDLTablixCell *dc = [[RDLTablixCell alloc] init];
  dc.item = cell;
  [data.cells addObject:dc];
  [body.rows addObject:data];

  // The body stays one cell: in a matrix the leaves of the two hierarchies multiply.
  NSArray<NSString *> *columnGroups = [self rdlEffectiveColumnGroups];
  NSArray<NSString *> *rowGroups = [self rdlEffectiveRowGroups];

  RDLTablixHierarchy *colH = [[RDLTablixHierarchy alloc] init];
  RDLTablixMember *innerCol = nil;
  for (NSUInteger depth = [columnGroups count]; depth > 0; depth--) {
    NSUInteger index = depth - 1;
    NSString *field = columnGroups[index];
    RDLTablixMember *cMem = [[RDLTablixMember alloc] init];
    cMem.groupName = [NSString stringWithFormat:@"%@_%@", self.name ?: @"Tablix", field];
    [cMem.groupExpressions
        addObject:[RDLValue valueReadingField:field]];
    RDLTablixHeader *chd = [[RDLTablixHeader alloc] init];
    chd.size = hh;
    RDLTextbox *cht = [[RDLTextbox alloc] init];
    cht.name = [NSString stringWithFormat:@"%@CHdr%@", self.name ?: @"T", RDLGroupSuffix(index)];
    cht.value = [RDLValue valueReadingField:field];
    cht.style.fontWeight = RDLFontWeightBold;
    cht.style.backgroundColor = @"#ece6d8";
    cht.style.textAlign = RDLTextAlignCenter;
    chd.item = cht;
    cMem.header = chd;
    if (innerCol)
      [cMem.members addObject:innerCol];
    innerCol = cMem;
  }
  if (innerCol)
    [colH.members addObject:innerCol];

  RDLTablixHierarchy *rowH = [[RDLTablixHierarchy alloc] init];
  RDLTablixMember *innerRow = nil;
  for (NSUInteger depth = [rowGroups count]; depth > 0; depth--) {
    NSUInteger index = depth - 1;
    NSString *field = rowGroups[index];
    RDLTablixMember *rMem = [[RDLTablixMember alloc] init];
    rMem.groupName = [NSString stringWithFormat:@"%@_%@", self.name ?: @"Tablix", field];
    [rMem.groupExpressions
        addObject:[RDLValue valueReadingField:field]];
    rMem.keepTogether = YES;
    RDLTablixHeader *rhd = [[RDLTablixHeader alloc] init];
    rhd.size = 1.2;
    RDLTextbox *rht = [[RDLTextbox alloc] init];
    rht.name = [NSString stringWithFormat:@"%@RHdr%@", self.name ?: @"T", RDLGroupSuffix(index)];
    rht.value = [RDLValue valueReadingField:field];
    rht.style.fontWeight = RDLFontWeightBold;
    rhd.item = rht;
    rMem.header = rhd;
    if (innerRow)
      [rMem.members addObject:innerRow];
    innerRow = rMem;
  }
  if (innerRow)
    [rowH.members addObject:innerRow];

  if (self.showGrandTotal) {
    RDLTablixRow *total = [[RDLTablixRow alloc] init];
    total.height = rh;
    RDLTextbox *tcell = [[RDLTextbox alloc] init];
    tcell.name = [NSString stringWithFormat:@"%@GT", self.name ?: @"T"];
    tcell.value = [RDLValue valueWithSource:cellValue];
    tcell.style.fontWeight = RDLFontWeightBold;
    tcell.style.textAlign = cell.style.textAlign;
    tcell.style.borderTop = [RDLBorder solidColor:@"#1a1916"];
    tcell.style.borderTop.width = [RDLLength points:0.5];
    RDLTablixCell *tcc = [[RDLTablixCell alloc] init];
    tcc.item = tcell;
    [total.cells addObject:tcc];
    [body.rows addObject:total];
    RDLTablixMember *tMem = [[RDLTablixMember alloc] init];
    tMem.keepWithGroup = RDLKeepWithGroupBefore;
    [rowH.members addObject:tMem];
  }

  self.repeatColumnHeaders = YES;
  if (![self.noRowsMessage length])
    self.noRowsMessage = @"No rows.";
  RDLTablixCell *corner = [[RDLTablixCell alloc] init];
  RDLTextbox *ct = [[RDLTextbox alloc] init];
  ct.name = [NSString stringWithFormat:@"%@Corner", self.name ?: @"T"];
  ct.value = [RDLValue literal:[NSString stringWithFormat:@"%@ \\ %@",
                                                         [rowGroups componentsJoinedByString:@" / "],
                                                         [columnGroups componentsJoinedByString:@" / "]]];
  ct.style.fontWeight = RDLFontWeightBold;
  ct.style.fontSize = [RDLLength points:8];
  ct.style.color = @"#5c574e";
  corner.item = ct;
  self.cornerRows = [NSMutableArray arrayWithObject:[NSMutableArray arrayWithObject:corner]];

  CGFloat headerW = 1.2 * (CGFloat)[rowGroups count];
  if (self.width < headerW + 2 * cw)
    self.width = headerW + 2 * cw;
  CGFloat wantH = hh + rh + (self.showGrandTotal ? rh : 0);
  if (self.height < wantH)
    self.height = wantH;

  self.tablixBody = body;
  self.columnHierarchy = colH;
  self.rowHierarchy = rowH;
  _stashHeaderH = hh;
  _stashRowH = rh;
}

// A rebuild keeps the group's filters: it redraws scaffolding, not what the report says about rows.
- (NSArray<RDLFilter *> *)rdlExistingFiltersForGroupField:(NSString *)field {
  NSString *wanted = [RDLValue sourceReadingField:field];
  NSMutableArray<RDLTablixMember *> *pending = [NSMutableArray array];
  [pending addObjectsFromArray:self.rowHierarchy.members];
  [pending addObjectsFromArray:self.columnHierarchy.members];
  while ([pending count]) {
    RDLTablixMember *m = [pending firstObject];
    [pending removeObjectAtIndex:0];
    for (RDLValue *e in m.groupExpressions)
      if ([[e source] isEqualToString:wanted])
        return [m.filters count] ? [m.filters copy] : nil;
    [pending addObjectsFromArray:m.members];
  }
  return nil;
}

- (RDLTablixMember *)rdlGroupMemberForField:(NSString *)field suffix:(NSString *)suffix {
  RDLTablixMember *gMem = [[RDLTablixMember alloc] init];
  gMem.groupName = [NSString stringWithFormat:@"%@_%@", self.name ?: @"Tablix", field];
  [gMem.groupExpressions addObject:[RDLValue valueReadingField:field]];
  [gMem.filters addObjectsFromArray:[self rdlExistingFiltersForGroupField:field] ?: @[]];
  gMem.keepTogether = YES;
  RDLTablixHeader *th = [[RDLTablixHeader alloc] init];
  th.size = kRDLGroupHeaderWidth;
  RDLTextbox *gh = [[RDLTextbox alloc] init];
  gh.name = [NSString stringWithFormat:@"%@G%@", self.name ?: @"T", suffix];
  gh.value = [RDLValue valueReadingField:field];
  gh.style.fontWeight = RDLFontWeightBold;
  gh.style.backgroundColor = @"#ece6d8";
  gh.style.verticalAlign = RDLVerticalAlignMiddle;
  th.item = gh;
  gMem.header = th;
  return gMem;
}

- (void)rdlBuildTable:(NSArray<RDLTablixColumnSpec *> *)cols headerHeight:(CGFloat)hh rowHeight:(CGFloat)rh {
  if (hh <= 0)
    hh = 0.3;
  if (rh <= 0)
    rh = 0.28;
  if ([self rdlIsMatrix]) {
    [self rdlBuildMatrix:cols headerHeight:hh rowHeight:rh];
    return;
  }
  // Only the details row: header and subtotal cells are scaffolding.
  NSMutableDictionary<NSNumber *, RDLItem *> *kepts = [NSMutableDictionary dictionary];
  RDLTablixRow *wasDetail =
      [_tablixBody.rows count] > 1 ? _tablixBody.rows[1] : _tablixBody.rows.firstObject;
  for (NSUInteger k = 0; k < [wasDetail.cells count]; k++) {
    RDLItem *was = wasDetail.cells[k].item;
    if (was != nil && ![was isKindOfClass:[RDLTextbox class]])
      kepts[@(k)] = was;
  }

  RDLTablixBody *body = [[RDLTablixBody alloc] init];
  RDLTablixRow *header = [[RDLTablixRow alloc] init];
  header.height = hh;
  RDLTablixRow *detail = [[RDLTablixRow alloc] init];
  detail.height = rh;
  RDLTablixHierarchy *colH = [[RDLTablixHierarchy alloc] init];
  NSInteger i = 0;
  NSString *sumField = nil;
  NSMutableArray<RDLTablixColumnSpec *> *specs = [NSMutableArray array];
  for (RDLTablixColumnSpec *c in cols) {
    RDLTablixColumn *tc = [[RDLTablixColumn alloc] init];
    tc.width = c.width;
    if (tc.width <= 0)
      tc.width = 1.6;
    [body.columns addObject:tc];
    [colH.members addObject:[[RDLTablixMember alloc] init]];

    RDLTextAlign align = c.align;
    RDLTextbox *ht = [[RDLTextbox alloc] init];
    ht.name = [NSString stringWithFormat:@"%@H%ld", self.name ?: @"T", (long)i];
    ht.value = [RDLValue valueWithSource:c.header];
    ht.style.fontWeight = RDLFontWeightBold;
    if (align != RDLTextAlignUnspecified)
      ht.style.textAlign = align;
    RDLTablixCell *hc = [[RDLTablixCell alloc] init];
    hc.item = ht;
    [header.cells addObject:hc];

    RDLTablixCell *dc = [[RDLTablixCell alloc] init];
    // A cell holding what a spec cannot describe (subreport, image, rectangle) was put there by someone, and is carried across.
    RDLItem *kept = kepts[@(i)];
    if (kept != nil) {
      dc.item = kept;
    } else if (c.kind == RDLTablixColumnKindSubreport) {
      RDLSubreport *sub = [[RDLSubreport alloc] init];
      sub.name = [NSString stringWithFormat:@"%@S%ld", self.name ?: @"T", (long)i];
      sub.reportName = c.report ?: @"";
      dc.item = sub;
    } else {
      RDLTextbox *dt = [[RDLTextbox alloc] init];
      dt.name = [NSString stringWithFormat:@"%@D%ld", self.name ?: @"T", (long)i];
      dt.value = [RDLValue valueWithSource:c.value];
      if (align != RDLTextAlignUnspecified)
        dt.style.textAlign = align;
      dc.item = dt;
    }
    [detail.cells addObject:dc];

    NSString *field = c.field;
    if (field)
      sumField = field;
    RDLTablixColumnSpec *spec = [c copy];
    spec.width = tc.width;
    [specs addObject:spec];
    i += 1;
  }
  [body.rows addObject:header];
  [body.rows addObject:detail];

  RDLTablixHierarchy *rowH = [[RDLTablixHierarchy alloc] init];
  RDLTablixMember *hMem = [[RDLTablixMember alloc] init];
  hMem.repeatOnNewPage = YES;
  hMem.keepWithGroup = RDLKeepWithGroupAfter;
  [rowH.members addObject:hMem];

  NSInteger extraRows = 0;
  NSArray<NSString *> *rowGroups = [self rdlEffectiveRowGroups];
  if ([rowGroups count]) {
    // Body row order must match the hierarchy's depth-first leaf order: details, then subtotals innermost out.
    for (NSUInteger depth = [rowGroups count]; depth > 0; depth--) {
      [body.rows addObject:[self rdlAggregateRow:specs
                                            label:@"Subtotal"
                                           prefix:RDLGroupPrefix(depth - 1)
                                           height:rh
                                    fallbackField:sumField]];
      extraRows += 1;
    }

    RDLTablixMember *dMem = [[RDLTablixMember alloc] init];
    dMem.groupName = [NSString stringWithFormat:@"%@_Details", self.name ?: @"Tablix"];
    RDLTablixMember *inner = dMem;
    for (NSUInteger depth = [rowGroups count]; depth > 0; depth--) {
      NSUInteger index = depth - 1;
      RDLTablixMember *gMem = [self rdlGroupMemberForField:rowGroups[index]
                                                    suffix:RDLGroupSuffix(index)];
      RDLTablixMember *footer = [[RDLTablixMember alloc] init];
      footer.keepWithGroup = RDLKeepWithGroupBefore;
      [gMem.members addObject:inner];
      [gMem.members addObject:footer];
      inner = gMem;
    }
    [rowH.members addObject:inner];

    self.repeatColumnHeaders = YES;
    if (![self.noRowsMessage length])
      self.noRowsMessage = @"No rows.";
    RDLTablixCell *corner = [[RDLTablixCell alloc] init];
    RDLTextbox *ct = [[RDLTextbox alloc] init];
    ct.name = [NSString stringWithFormat:@"%@Corner", self.name ?: @"T"];
    ct.value = [RDLValue literal:[rowGroups componentsJoinedByString:@" / "]];
    ct.style.fontWeight = RDLFontWeightBold;
    ct.style.fontSize = [RDLLength points:8];
    ct.style.color = @"#5c574e";
    corner.item = ct;
    self.cornerRows = [NSMutableArray arrayWithObject:[NSMutableArray arrayWithObject:corner]];
  } else {
    RDLTablixMember *dMem = [[RDLTablixMember alloc] init];
    dMem.groupName = [NSString stringWithFormat:@"%@_Details", self.name ?: @"Tablix"];
    [rowH.members addObject:dMem];
    self.cornerRows = [NSMutableArray array];
  }

  if (self.showGrandTotal) {
    [body.rows addObject:[self rdlAggregateRow:specs
                                          label:@"Total"
                                         prefix:@"GT"
                                         height:rh
                                  fallbackField:sumField]];
    RDLTablixMember *tMem = [[RDLTablixMember alloc] init];
    tMem.keepWithGroup = RDLKeepWithGroupBefore;
    [rowH.members addObject:tMem];
    extraRows += 1;
  }

  if ([rowGroups count]) {
    CGFloat bodyW = 0;
    for (RDLTablixColumn *tc in body.columns)
      bodyW += tc.width;
    // -rdlSpecsFittingWidth: has already shrunk columns that had a width to fit; this only grows a tablix that had none.
    CGFloat headerW = [self rdlRowHeaderWidthForGroupCount:[rowGroups count]];
    if (self.width < bodyW + headerW)
      self.width = bodyW + headerW;
  }
  if (self.height < hh + rh + extraRows * rh)
    self.height = hh + rh + extraRows * rh;

  self.tablixBody = body;
  self.columnHierarchy = colH;
  self.rowHierarchy = rowH;
  _stashHeaderH = hh;
  _stashRowH = rh;
}


@end
