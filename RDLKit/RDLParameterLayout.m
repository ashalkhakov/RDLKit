/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLReport.h"

// Report Builder's grid for a new report.
static const NSUInteger kRDLDefaultParameterColumns = 4;
static const NSUInteger kRDLDefaultParameterRows = 2;

@implementation RDLParameterCell

+ (instancetype)cellWithParameterName:(NSString *)name column:(NSUInteger)column row:(NSUInteger)row {
  RDLParameterCell *cell = [[self alloc] init];
  cell.parameterName = name;
  cell.column = column;
  cell.row = row;
  return cell;
}

- (id)copyWithZone:(NSZone *)zone {
  RDL_UNUSED(zone);
  return [[self class] cellWithParameterName:_parameterName column:_column row:_row];
}

@end

@implementation RDLParameterLayout

+ (instancetype)defaultLayout {
  RDLParameterLayout *layout = [[self alloc] init];
  layout.numberOfColumns = kRDLDefaultParameterColumns;
  layout.numberOfRows = kRDLDefaultParameterRows;
  return layout;
}

- (instancetype)init {
  self = [super init];
  if (self) {
    _numberOfColumns = 1;
    _numberOfRows = 1;
    _cells = @[];
  }
  return self;
}

- (id)copyWithZone:(NSZone *)zone {
  RDL_UNUSED(zone);
  RDLParameterLayout *copy = [[[self class] alloc] init];
  copy.numberOfColumns = _numberOfColumns;
  copy.numberOfRows = _numberOfRows;
  copy.cells = [[NSArray alloc] initWithArray:_cells copyItems:YES];
  return copy;
}

- (void)setNumberOfColumns:(NSUInteger)count {
  _numberOfColumns = MAX(count, (NSUInteger)1);
}

- (void)setNumberOfRows:(NSUInteger)count {
  _numberOfRows = MAX(count, (NSUInteger)1);
}

- (RDLParameterCell *)cellOfParameterNamed:(NSString *)name {
  for (RDLParameterCell *cell in _cells)
    if ([cell.parameterName isEqualToString:name])
      return cell;
  return nil;
}

- (NSString *)parameterNameAtColumn:(NSUInteger)column row:(NSUInteger)row {
  for (RDLParameterCell *cell in _cells)
    if (cell.column == column && cell.row == row)
      return cell.parameterName;
  return nil;
}

- (BOOL)holdsColumn:(NSUInteger)column row:(NSUInteger)row {
  return column < _numberOfColumns && row < _numberOfRows;
}

static NSString *RDLCellKey(NSUInteger column, NSUInteger row) {
  return [NSString stringWithFormat:@"%lu,%lu", (unsigned long)column, (unsigned long)row];
}

- (RDLParameterLayout *)layoutPlacingParameterNames:(NSArray<NSString *> *)names {
  RDLParameterLayout *placed = [[[self class] alloc] init];
  placed.numberOfColumns = _numberOfColumns;
  placed.numberOfRows = _numberOfRows;
  NSMutableArray<RDLParameterCell *> *cells = [NSMutableArray array];
  NSMutableSet<NSString *> *taken = [NSMutableSet set];
  NSMutableArray<NSString *> *unplaced = [NSMutableArray array];
  for (NSString *name in names) {
    RDLParameterCell *own = [self cellOfParameterNamed:name];
    if (own && [self holdsColumn:own.column row:own.row] && ![taken containsObject:RDLCellKey(own.column, own.row)]) {
      [cells addObject:[own copy]];
      [taken addObject:RDLCellKey(own.column, own.row)];
    } else {
      [unplaced addObject:name];
    }
  }
  NSUInteger next = 0;
  for (NSString *name in unplaced) {
    NSUInteger column, row;
    do {
      column = next % _numberOfColumns;
      row = next / _numberOfColumns;
      next++;
    } while ([taken containsObject:RDLCellKey(column, row)]);
    [cells addObject:[RDLParameterCell cellWithParameterName:name column:column row:row]];
    [taken addObject:RDLCellKey(column, row)];
    placed.numberOfRows = MAX(placed.numberOfRows, row + 1);
  }
  placed.cells = cells;
  return placed;
}

- (BOOL)moveParameterNamed:(NSString *)name toColumn:(NSUInteger)column row:(NSUInteger)row {
  RDLParameterCell *cell = [self cellOfParameterNamed:name];
  if (cell == nil || ![self holdsColumn:column row:row])
    return NO;
  NSString *there = [self parameterNameAtColumn:column row:row];
  if (there && ![there isEqualToString:name])
    return NO;
  cell.column = column;
  cell.row = row;
  return YES;
}

- (void)renameParameterNamed:(NSString *)was to:(NSString *)name {
  [self cellOfParameterNamed:was].parameterName = name;
}

- (void)removeParameterNamed:(NSString *)name {
  self.cells = [_cells filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(RDLParameterCell *cell, NSDictionary *bindings) {
    RDL_UNUSED(bindings);
    return ![cell.parameterName isEqualToString:name];
  }]];
}

- (void)insertColumnAtIndex:(NSUInteger)index {
  for (RDLParameterCell *cell in _cells)
    if (cell.column >= index)
      cell.column += 1;
  self.numberOfColumns = _numberOfColumns + 1;
}

- (void)insertRowAtIndex:(NSUInteger)index {
  for (RDLParameterCell *cell in _cells)
    if (cell.row >= index)
      cell.row += 1;
  self.numberOfRows = _numberOfRows + 1;
}

- (BOOL)canRemoveColumnAtIndex:(NSUInteger)index {
  if (_numberOfColumns < 2 || index >= _numberOfColumns)
    return NO;
  for (RDLParameterCell *cell in _cells)
    if (cell.column == index)
      return NO;
  return YES;
}

- (BOOL)canRemoveRowAtIndex:(NSUInteger)index {
  if (_numberOfRows < 2 || index >= _numberOfRows)
    return NO;
  for (RDLParameterCell *cell in _cells)
    if (cell.row == index)
      return NO;
  return YES;
}

- (BOOL)removeColumnAtIndex:(NSUInteger)index {
  if (![self canRemoveColumnAtIndex:index])
    return NO;
  for (RDLParameterCell *cell in _cells)
    if (cell.column > index)
      cell.column -= 1;
  self.numberOfColumns = _numberOfColumns - 1;
  return YES;
}

- (BOOL)removeRowAtIndex:(NSUInteger)index {
  if (![self canRemoveRowAtIndex:index])
    return NO;
  for (RDLParameterCell *cell in _cells)
    if (cell.row > index)
      cell.row -= 1;
  self.numberOfRows = _numberOfRows - 1;
  return YES;
}

@end

@implementation RDLReport (RDLParameterLayout)

- (RDLParameterLayout *)placedParameterLayout {
  return [self.parameterLayout layoutPlacingParameterNames:[self.parameters valueForKey:@"name"] ?: @[]];
}

@end
