/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLEditorInternal.h"

// Datasets, their fields and options, and the report's embedded images.

// The methods the class declares are implemented here.
#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"

@implementation RDLEditor (RDLData)

#pragma mark - Datasets

- (void)addDataSet:(RDLDataSet *)dataSet {
  RDLReport *report = self.document.report;
  if (report == nil || dataSet == nil)
    return;
  if (report.dataSets == nil)
    report.dataSets = [NSMutableArray array];
  [self beginGroup:@"Add Dataset"];
  [[self undoProxy] removeDataSet:dataSet];
  [report.dataSets addObject:dataSet];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeStructure]];
}

- (void)removeDataSet:(RDLDataSet *)dataSet {
  RDLReport *report = self.document.report;
  NSUInteger index = dataSet ? [report.dataSets indexOfObject:dataSet] : NSNotFound;
  if (index == NSNotFound)
    return;
  [self beginGroup:@"Remove Dataset"];
  // Restored where it was, not appended: the order is what the dataset popups
  // and the navigator show.
  [[self undoProxy] insertDataSet:dataSet atIndex:index];
  [report.dataSets removeObjectAtIndex:index];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeStructure]];
}

- (void)insertDataSet:(RDLDataSet *)dataSet atIndex:(NSUInteger)index {
  RDLReport *report = self.document.report;
  if (report == nil || dataSet == nil || index > [report.dataSets count])
    return;
  [self beginGroup:@"Add Dataset"];
  [[self undoProxy] removeDataSet:dataSet];
  [report.dataSets insertObject:dataSet atIndex:index];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeStructure]];
}

- (void)setFields:(NSArray *)fields ofDataSet:(RDLDataSet *)dataSet {
  if (dataSet == nil)
    return;
  // Each field as it is now, not the same objects: the panes edit the fields
  // themselves before handing them over, so an array copy would be a snapshot
  // of what they have already become, and undo would do nothing.
  NSMutableArray *old = [NSMutableArray array];
  for (RDLField *field in dataSet.fields)
    [old addObject:[field copy]];
  // A field renamed in place: the pieces kept under it are found by a path
  // that names it, so they move with it. Only when the list is the same length
  // -- a rename does not add or remove one, and pairing them off across an
  // added or removed field would carry one field's pieces onto another.
  if ([old count] == [fields count])
    for (NSUInteger i = 0; i < [old count]; i++)
      [self.document.report renameKeptPiecesOfElement:@"Field"
                                             from:[old[i] name]
                                               to:[fields[i] name]];
  [self beginGroup:@"Edit Fields"];
  [[self undoProxy] setFields:old ofDataSet:dataSet];
  dataSet.fields = [fields copy];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeStructure]];
}
- (void)addDataSource:(RDLDataSource *)source {
  if (source == nil)
    return;
  [self beginGroup:@"Add Data Source"];
  [[self undoProxy] removeDataSource:source];
  [self.document.report.dataSources addObject:source];
  [self.document.report resolveDataSources];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeReport]];
}

- (void)removeDataSource:(RDLDataSource *)source {
  RDLReport *report = self.document.report;
  NSUInteger index = source ? [report.dataSources indexOfObject:source] : NSNotFound;
  if (index == NSNotFound)
    return;
  [self beginGroup:@"Remove Data Source"];
  [[self undoProxy] addDataSource:source];
  [report.dataSources removeObjectAtIndex:index];
  [self.document.report resolveDataSources];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeReport]];
}

- (void)renameDataSource:(RDLDataSource *)source to:(NSString *)name {
  if (source == nil || [name length] == 0 || [source.name isEqualToString:name])
    return;
  NSString *was = source.name;
  [self beginGroup:@"Rename Data Source"];
  [[self undoProxy] renameDataSource:source to:was];
  source.name = name;
  // The pieces of the file kept under it are found by a path that names it.
  [self.document.report renameKeptPiecesOfElement:@"DataSource" from:was to:name];
  // Every dataset that named it. A rename that left them pointing at nothing
  // would empty the report the next time it was bound.
  for (RDLDataSet *ds in self.document.report.dataSets)
    if ([ds.dataSourceName isEqualToString:was])
      ds.dataSourceName = name;
  [self.document.report resolveDataSources];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeReport]];
}

- (void)setDataSourceName:(NSString *)name ofDataSet:(RDLDataSet *)dataSet {
  if (dataSet == nil || [dataSet.dataSourceName isEqualToString:name])
    return;
  NSString *was = dataSet.dataSourceName;
  [self beginGroup:@"Choose Data Source"];
  [[self undoProxy] setDataSourceName:was ofDataSet:dataSet];
  dataSet.dataSourceName = name;
  [self.document.report resolveDataSources];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeStructure]];
}

- (void)addParameter:(RDLParameter *)parameter {
  [self insertParameter:parameter atIndex:[self.document.report.parameters count]];
}

- (void)insertParameter:(RDLParameter *)parameter atIndex:(NSUInteger)index {
  NSMutableArray<RDLParameter *> *parameters = self.document.report.parameters;
  if (parameter == nil || [parameters indexOfObjectIdenticalTo:parameter] != NSNotFound)
    return;
  [self beginGroup:@"Add Parameter"];
  [[self undoProxy] removeParameter:parameter];
  [parameters insertObject:parameter atIndex:MIN(index, [parameters count])];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeReport]];
}

- (BOOL)moveParameter:(RDLParameter *)parameter toIndex:(NSUInteger)index {
  NSMutableArray<RDLParameter *> *parameters = self.document.report.parameters;
  NSUInteger from = parameter ? [parameters indexOfObjectIdenticalTo:parameter] : NSNotFound;
  if (from == NSNotFound || index >= [parameters count] || index == from)
    return NO;
  [self beginGroup:@"Move Parameter"];
  [[self undoProxy] moveParameter:parameter toIndex:from];
  [parameters removeObjectAtIndex:from];
  [parameters insertObject:parameter atIndex:index];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeReport]];
  return YES;
}

- (void)removeParameter:(RDLParameter *)parameter {
  NSUInteger index =
      parameter ? [self.document.report.parameters indexOfObject:parameter] : NSNotFound;
  if (index == NSNotFound)
    return;
  [self beginGroup:@"Remove Parameter"];
  // Back where it was: the order is the order they are asked in, and what a
  // cascading parameter may read.
  [[self undoProxy] insertParameter:parameter atIndex:index];
  [self.document.report.parameters removeObjectAtIndex:index];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeReport]];
}

// One setting of one parameter, undoably -- the same shape the inspector uses
// for an item's properties, because it is the same kind of edit.
- (void)setValue:(id)value forKeyPath:(NSString *)keyPath ofParameter:(RDLParameter *)parameter {
  if (parameter == nil || [keyPath length] == 0)
    return;
  id old = [parameter valueForKeyPath:keyPath];
  if (old == value || [old isEqual:value])
    return;
  [self beginGroup:@"Edit Parameter"];
  [[self undoProxy] setValue:old forKeyPath:keyPath ofParameter:parameter];
  if ([keyPath isEqualToString:@"name"])
    [self.document.report renameKeptPiecesOfElement:@"ReportParameter" from:old to:value];
  [parameter setValue:value forKeyPath:keyPath];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeReport]];
}

- (void)setValidValues:(NSArray *)values ofParameter:(RDLParameter *)parameter {
  if (parameter == nil || [parameter.validValues isEqualToArray:values ?: @[]])
    return;
  NSArray *old = [parameter.validValues copy];
  [self beginGroup:@"Edit Parameter"];
  [[self undoProxy] setValidValues:old ofParameter:parameter];
  [parameter.validValues removeAllObjects];
  [parameter.validValues addObjectsFromArray:values ?: @[]];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeReport]];
}

- (void)setValidValues:(NSArray<RDLValue *> *)values
                labels:(NSDictionary<NSString *, RDLValue *> *)labels
           ofParameter:(RDLParameter *)parameter {
  if (parameter == nil)
    return;
  NSDictionary<NSString *, RDLValue *> *oldLabels = [parameter.validValueLabels copy] ?: @{};
  BOOL sameLabels = [oldLabels count] == [labels count];
  for (NSString *key in labels)
    sameLabels = sameLabels && [[oldLabels[key] source] isEqualToString:[labels[key] source]];
  NSArray *wasSources = [parameter.validValues valueForKey:@"source"];
  BOOL sameValues = [wasSources isEqualToArray:[values valueForKey:@"source"] ?: @[]];
  if (sameValues && sameLabels)
    return;
  [self beginGroup:@"Edit Parameter"];
  [[self undoProxy] setValidValues:[parameter.validValues copy] labels:oldLabels ofParameter:parameter];
  [parameter.validValues removeAllObjects];
  [parameter.validValues addObjectsFromArray:values ?: @[]];
  parameter.validValueLabels = [labels mutableCopy] ?: [NSMutableDictionary dictionary];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeReport]];
}

#pragma mark - Embedded images

// What a name became, compared as an embedded image's name is: without regard
// to case. nil when it was not renamed, or is an expression.
static NSString *RDLRenamed(NSDictionary<NSString *, NSString *> *renames, NSString *name) {
  if ([name length] == 0)
    return nil;
  for (NSString *old in renames)
    if ([old caseInsensitiveCompare:name] == NSOrderedSame)
      return renames[old];
  return nil;
}

- (void)addEmbeddedImage:(RDLEmbeddedImage *)image {
  NSMutableArray<RDLEmbeddedImage *> *images = self.document.report.embeddedImages;
  if (image == nil || [images indexOfObjectIdenticalTo:image] != NSNotFound)
    return;
  [self beginGroup:@"Import Image"];
  [[self undoProxy] setEmbeddedImages:[images copy] renaming:@{}];
  [images addObject:image];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeReport]];
}

- (void)setEmbeddedImages:(NSArray<RDLEmbeddedImage *> *)images
                 renaming:(NSDictionary<NSString *, NSString *> *)renames {
  RDLReport *report = self.document.report;
  NSArray<RDLEmbeddedImage *> *was = [report.embeddedImages copy] ?: @[];
  BOOL same = [was isEqualToArray:images ?: @[]] && [renames count] == 0;
  if (same)
    return;
  [self beginGroup:@"Embedded Images"];
  // Undo renames back, from the new names to the old.
  NSMutableDictionary<NSString *, NSString *> *back = [NSMutableDictionary dictionary];
  for (NSString *old in renames)
    back[renames[old]] = old;
  [[self undoProxy] setEmbeddedImages:was renaming:back];
  if (report.embeddedImages == nil)
    report.embeddedImages = [NSMutableArray array];
  [report.embeddedImages setArray:images ?: @[]];
  // An image showing an embedded image by name shows it under its new one.
  for (RDLItem *item in [report allItemsIncludingNested]) {
    if (![item isKindOfClass:[RDLImage class]])
      continue;
    RDLImage *image = (RDLImage *)item;
    // By name, not by an expression, which says its name only when it runs.
    NSString *renamed = image.source == RDLImageSourceEmbedded ? RDLRenamed(renames, image.value.literal) : nil;
    if (renamed != nil)
      [self setValue:[RDLValue literal:renamed] forKeyPath:@"value" ofItem:image];
  }
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeReport]];
}

// Whether two datasets' options -- everything -setOptionsOfDataSet:from: sets
// -- are the same.
static BOOL RDLDataSetOptionsEqual(RDLDataSet *a, RDLDataSet *b) {
  if (a.commandType != b.commandType || a.timeout != b.timeout || a.caseSensitivity != b.caseSensitivity ||
      a.accentSensitivity != b.accentSensitivity || a.kanatypeSensitivity != b.kanatypeSensitivity ||
      a.widthSensitivity != b.widthSensitivity || a.interpretSubtotalsAsDetails != b.interpretSubtotalsAsDetails ||
      !(a.collation == b.collation || [a.collation isEqualToString:b.collation]) ||
      [a.queryParameters count] != [b.queryParameters count])
    return NO;
  for (NSUInteger i = 0; i < [a.queryParameters count]; i++) {
    RDLQueryParameter *x = a.queryParameters[i], *y = b.queryParameters[i];
    if (![x.name ?: @"" isEqualToString:y.name ?: @""] || x.dataType != y.dataType ||
        ![[x.value source] ?: @"" isEqualToString:[y.value source] ?: @""])
      return NO;
  }
  return YES;
}

static void RDLCopyDataSetOptions(RDLDataSet *into, RDLDataSet *from) {
  into.queryParameters = [from.queryParameters copy] ?: @[];
  into.commandType = from.commandType;
  into.timeout = from.timeout;
  into.collation = from.collation;
  into.caseSensitivity = from.caseSensitivity;
  into.accentSensitivity = from.accentSensitivity;
  into.kanatypeSensitivity = from.kanatypeSensitivity;
  into.widthSensitivity = from.widthSensitivity;
  into.interpretSubtotalsAsDetails = from.interpretSubtotalsAsDetails;
}

- (BOOL)setOptionsOfDataSet:(RDLDataSet *)dataSet from:(RDLDataSet *)options {
  if (dataSet == nil || options == nil || RDLDataSetOptionsEqual(dataSet, options))
    return NO;
  RDLDataSet *was = [[RDLDataSet alloc] init];
  RDLCopyDataSetOptions(was, dataSet);
  RDLCopyDataSetOptions(dataSet, options);
  [self beginGroup:@"Dataset Properties"];
  [[self undoProxy] setOptionsOfDataSet:dataSet from:was];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeStructure]];
  return YES;
}

- (void)setQuery:(NSString *)query ofDataSet:(RDLDataSet *)dataSet {
  if (dataSet == nil || [dataSet.commandText isEqualToString:query])
    return;
  NSString *old = dataSet.commandText;
  [self beginGroup:@"Edit Query"];
  [[self undoProxy] setQuery:old ofDataSet:dataSet];
  dataSet.commandText = query;
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeStructure]];
}

- (void)setProvider:(NSString *)provider
      connectString:(NSString *)connectString
       ofDataSource:(RDLDataSource *)source {
  if (source == nil)
    return;
  NSString *oldProvider = source.dataProvider;
  NSString *oldConnect = source.connectString;
  if ([oldProvider isEqualToString:provider] && [oldConnect isEqualToString:connectString])
    return;
  [self beginGroup:@"Edit Data Source"];
  [[self undoProxy] setProvider:oldProvider connectString:oldConnect ofDataSource:source];
  source.dataProvider = provider;
  source.connectString = connectString;
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeStructure]];
}

- (void)setRows:(NSArray *)rows fields:(NSArray *)fields ofDataSet:(RDLDataSet *)dataSet {
  if (dataSet == nil)
    return;
  dataSet.rows = rows;
  if (fields != nil)
    dataSet.fields = fields;
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeData]];
}

- (void)setFilters:(NSArray<RDLFilter *> *)filters ofDataSet:(RDLDataSet *)dataSet {
  if (dataSet == nil)
    return;
  NSArray *old = [dataSet.filters copy];
  [self beginGroup:@"Filter Dataset"];
  [[self undoProxy] setFilters:old ofDataSet:dataSet];
  [dataSet.filters removeAllObjects];
  [dataSet.filters addObjectsFromArray:filters ?: @[]];
  [self endGroup];
  // Structure, because what a dataset keeps changes what every region bound to
  // it renders.
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeStructure]];
}


- (void)renameDataSet:(RDLDataSet *)dataSet to:(NSString *)name {
  RDLReport *report = self.document.report;
  NSString *old = dataSet.name;
  if (report == nil || dataSet == nil || [name length] == 0 || [name isEqualToString:old])
    return;
  [self beginGroup:@"Rename Dataset"];
  [[self undoProxy] renameDataSet:dataSet to:old];
  dataSet.name = name;
  [report renameKeptPiecesOfElement:@"DataSet" from:old to:name];
  // Every region that named it. Charts and tablixes both carry a dataSetName;
  // a rename that left them behind would silently unbind them.
  for (RDLBand *band in [report allBands])
    RDLRenameDataSetInItems(band.items, old, name);
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeStructure]];
}

@end
