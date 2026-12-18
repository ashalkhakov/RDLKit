/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLReport.h"
#import "RDLDataProvider.h"

// The query that takes everything in a document, which renders rather than
// silently reading nothing.
static NSString *const kRDLEverythingQuery = @"$[*]";

// The first of prefix1, prefix2, ... that `taken` does not hold.
static NSString *RDLFirstFreeName(NSString *prefix, BOOL (^taken)(NSString *name)) {
  for (NSUInteger n = 1;; n++) {
    NSString *name = [NSString stringWithFormat:@"%@%lu", prefix, (unsigned long)n];
    if (!taken(name))
      return name;
  }
}

@implementation RDLReport (RDLNaming)

+ (BOOL)isValidName:(NSString *)name {
  if ([name length] == 0 || ![[NSCharacterSet letterCharacterSet] characterIsMember:[name characterAtIndex:0]])
    return NO;
  NSMutableCharacterSet *allowed = [NSMutableCharacterSet alphanumericCharacterSet];
  [allowed addCharactersInString:@"_"];
  return [name rangeOfCharacterFromSet:[allowed invertedSet]].location == NSNotFound;
}

- (BOOL)itemName:(NSString *)name isTakenBesides:(RDLItem *)item {
  for (RDLItem *it in [self allItemsIncludingNested])
    if (it != item && [it.name isEqualToString:name])
      return YES;
  return NO;
}

- (NSString *)itemNameWithPrefix:(NSString *)prefix besides:(RDLItem *)besides {
  NSMutableSet<NSString *> *used = [NSMutableSet set];
  for (RDLItem *it in [self allItemsIncludingNested])
    if (it.name)
      [used addObject:it.name];
  for (RDLItem *it in [besides itemsIncludingNested])
    if (it.name)
      [used addObject:it.name];
  return RDLFirstFreeName([prefix length] ? prefix : @"Item", ^BOOL(NSString *name) {
    return [used containsObject:name];
  });
}

- (void)renameItemTree:(RDLItem *)item apartFrom:(NSMutableSet<NSString *> *)used {
  if (item == nil)
    return;
  item.name = RDLFirstFreeName(item.rdlElementName ?: @"Item", ^BOOL(NSString *name) {
    return [used containsObject:name];
  });
  [used addObject:item.name];
  for (RDLItem *child in item.childItems)
    [self renameItemTree:child apartFrom:used];
}

- (void)renameItemTreeApart:(RDLItem *)item {
  NSMutableSet<NSString *> *used = [NSMutableSet set];
  for (RDLItem *it in [self allItemsIncludingNested])
    if (it.name)
      [used addObject:it.name];
  [self renameItemTree:item apartFrom:used];
}

- (NSString *)whyItemName:(NSString *)name isRefusedFor:(RDLItem *)item {
  if ([name length] == 0)
    return @"Every element needs a name.";
  if (![[NSCharacterSet letterCharacterSet] characterIsMember:[name characterAtIndex:0]])
    return @"A name starts with a letter.";
  if (![RDLReport isValidName:name])
    return @"A name holds letters, digits and underscores only — no spaces.";
  if ([self itemName:name isTakenBesides:item])
    return [NSString stringWithFormat:@"Something else in this report is already called %@.", name];
  return nil;
}

@end

@implementation RDLReport (RDLMaking)

- (RDLDataSource *)newDataSource {
  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.name = RDLFirstFreeName(@"DataSource", ^BOOL(NSString *name) {
    return [self dataSourceNamed:name] != nil;
  });
  source.dataProvider = RDLStringFromDataProviderKind(RDLDataProviderKindJSON);
  source.connectString = @"";
  return source;
}

- (RDLDataSet *)newDataSet {
  RDLDataSet *dataSet = [[RDLDataSet alloc] init];
  dataSet.name = RDLFirstFreeName(@"DataSet", ^BOOL(NSString *name) {
    return [self dataSetNamed:name] != nil;
  });
  dataSet.dataSourceName = [[self.dataSources firstObject] name];
  dataSet.commandText = kRDLEverythingQuery;
  return dataSet;
}

- (RDLParameter *)newParameter {
  RDLParameter *parameter = [[RDLParameter alloc] init];
  parameter.name = RDLFirstFreeName(@"Parameter", ^BOOL(NSString *name) {
    return [self parameterNamed:name] != nil;
  });
  parameter.prompt = parameter.name;
  parameter.dataType = RDLParameterDataTypeString;
  return parameter;
}

@end

@implementation RDLDataSet (RDLMaking)

- (BOOL)hasFieldNamed:(NSString *)name {
  for (RDLField *field in self.fields)
    if ([field.name isEqualToString:name])
      return YES;
  return NO;
}

- (RDLField *)newField {
  RDLField *field = [[RDLField alloc] init];
  field.name = RDLFirstFreeName(@"Column", ^BOOL(NSString *name) {
    return [self hasFieldNamed:name];
  });
  field.dataField = field.name;
  field.dataType = RDLFieldDataTypeString;
  return field;
}

- (RDLField *)newCalculatedField {
  RDLField *field = [[RDLField alloc] init];
  field.name = RDLFirstFreeName(@"Calculated", ^BOOL(NSString *name) {
    return [self hasFieldNamed:name];
  });
  field.value = [RDLValue valueWithSource:@"=Nothing"];
  field.dataType = RDLFieldDataTypeString;
  return field;
}

@end

@implementation RDLVariable (RDLMaking)

+ (RDLVariable *)newVariableBesides:(NSArray<RDLVariable *> *)others {
  NSMutableSet<NSString *> *taken = [NSMutableSet set];
  for (RDLVariable *variable in others)
    if (variable.name)
      [taken addObject:[variable.name lowercaseString]];
  RDLVariable *variable = [[RDLVariable alloc] init];
  variable.name = RDLFirstFreeName(@"Variable", ^BOOL(NSString *name) {
    return [taken containsObject:[name lowercaseString]];
  });
  return variable;
}

@end
