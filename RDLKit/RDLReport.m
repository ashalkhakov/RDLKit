#import "RDLReport.h"
#import "RDLCode.h"

#import "RDLReportInternal.h"


@implementation RDLBand
- (instancetype)init {
  self = [super init];
  if (self) {
    _items = [NSMutableArray array];
    // MS-RDL: a page section prints on neither the first page nor the last
    // unless it says so.
    _printOnFirstPage = NO;
    _printOnLastPage = NO;
    // And a band nobody has given a height to is not on the paper at all. Half
    // an inch here is what made an absent PageHeader into half an inch of
    // blank paper on every page; a report that wants a band says how tall.
    _height = 0;
  }
  return self;
}
@end

@implementation RDLField

- (id)copyWithZone:(NSZone *)zone {
  RDLField *copy = [[[self class] allocWithZone:zone] init];
  copy.name = _name;
  copy.dataField = _dataField;
  copy.value = _value;
  copy.dataType = _dataType;
  return copy;
}
- (NSString *)rowKey {
  if ([self isCalculated])
    return nil;
  return [_dataField length] ? _dataField : _name;
}


// The one rule for telling the kinds apart, so nothing has to remember that it
// is written as "the value is not nil".
- (BOOL)isCalculated {
  return self.value != nil;
}
@end

@implementation RDLEmbeddedImage
@end

@implementation RDLDataSet
- (RDLField *)fieldNamed:(NSString *)name {
  if ([name length] == 0)
    return nil;
  for (RDLField *field in _fields)
    if ([field.name caseInsensitiveCompare:name] == NSOrderedSame)
      return field;
  return nil;
}

- (NSString *)rowKeyForFieldNamed:(NSString *)name {
  NSString *key = [[self fieldNamed:name] rowKey];
  return [key length] ? key : name;
}


// The two halves of the link, kept honest: whichever is set, the other follows
// or is dropped. Only the setters are written, so the ivars and getters are
// still synthesised.
- (void)setDataSourceName:(NSString *)name {
  _dataSourceName = [name copy];
  if (_dataSource != nil && ![_dataSource.name isEqualToString:_dataSourceName])
    _dataSource = nil;
}

- (void)setDataSource:(RDLDataSource *)source {
  _dataSource = source;
  if (source != nil)
    _dataSourceName = [source.name copy];
}

- (instancetype)init {
  self = [super init];
  if (self) {
    _filters = [NSMutableArray array];
  }
  return self;
}

- (void)setFieldNames:(NSArray<NSString *> *)names {
  NSMutableArray<RDLField *> *out = [NSMutableArray arrayWithCapacity:[names count]];
  for (NSString *name in names) {
    RDLField *field = [[RDLField alloc] init];
    field.name = name;
    [out addObject:field];
  }
  self.fields = out;
}

- (NSArray<NSString *> *)fieldNames {
  NSMutableArray<NSString *> *names = [NSMutableArray arrayWithCapacity:[_fields count]];
  for (RDLField *field in _fields)
    [names addObject:field.name ?: @""];
  return names;
}
@end

@implementation RDLDataSource
@end

@implementation RDLPreservedNode

// Written down from what was read, a piece at a time. The node itself is not
// kept: what a report carries between a read and a write is data.
+ (instancetype)pieceOfNode:(NSXMLNode *)node {
  if (node == nil)
    return nil;
  RDLPreservedNode *piece = [[self alloc] init];
  piece.kind = node.kind;
  piece.name = node.name ?: @"";
  if (node.kind != NSXMLElementKind) {
    piece.value = node.stringValue ?: @"";
    return piece;
  }
  NSXMLElement *element = (NSXMLElement *)node;
  NSMutableArray<RDLPreservedNode *> *attributes = [NSMutableArray array];
  for (NSXMLNode *attribute in [element attributes])
    // A namespace declaration is not a piece: the prefixes go on the root.
    if (![attribute.name hasPrefix:@"xmlns"])
      [attributes addObject:[self pieceOfNode:attribute]];
  NSMutableArray<RDLPreservedNode *> *children = [NSMutableArray array];
  for (NSXMLNode *child in [element children]) {
    RDLPreservedNode *kid = [self pieceOfNode:child];
    if (kid != nil)
      [children addObject:kid];
  }
  piece.attributes = attributes;
  piece.children = children;
  return piece;
}

- (NSString *)attributeNamed:(NSString *)name {
  for (RDLPreservedNode *attribute in _attributes)
    if ([attribute.name isEqualToString:name])
      return attribute.value;
  return nil;
}

@end

@implementation RDLQueryParameter
@end

@implementation RDLDataSetReference
@end

@implementation RDLParameter
- (instancetype)init {
  self = [super init];
  if (self) {
    _defaultValues = [NSMutableArray array];
    _validValues = [NSMutableArray array];
    _validValueLabels = [NSMutableDictionary dictionary];
  }
  return self;
}

- (RDLValue *)defaultValue {
  return [_defaultValues firstObject];
}

- (void)setDefaultValue:(RDLValue *)value {
  [_defaultValues removeAllObjects];
  if (value != nil)
    [_defaultValues addObject:value];
}

- (RDLValue *)labelForValidValue:(NSString *)value {
  return value ? _validValueLabels[value] : nil;
}
@end

const CGFloat RDLDefaultColumnSpacing = 0.5;

@implementation RDLPaperSize
+ (instancetype)paperNamed:(NSString *)name width:(CGFloat)width height:(CGFloat)height {
  RDLPaperSize *paper = [[self alloc] init];
  paper->_name = [name copy];
  paper->_width = width;
  paper->_height = height;
  return paper;
}
@end

@implementation RDLPage
- (instancetype)init {
  self = [super init];
  if (self) {
    _pageWidth = 8.5;
    _pageHeight = 11.0;
    _leftMargin = _rightMargin = _topMargin = _bottomMargin = 0.5;
    _columns = 1;
    _columnSpacing = RDLDefaultColumnSpacing;
  }
  return self;
}
+ (NSArray<RDLPaperSize *> *)standardSizes {
  static NSArray *sizes = nil;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    sizes = @[
      [RDLPaperSize paperNamed:@"Letter 8.5 × 11" width:8.5 height:11.0],
      [RDLPaperSize paperNamed:@"A4 210 × 297 mm" width:8.27 height:11.69],
      [RDLPaperSize paperNamed:@"Legal 8.5 × 14" width:8.5 height:14.0],
      [RDLPaperSize paperNamed:@"Tabloid 11 × 17" width:11.0 height:17.0],
      [RDLPaperSize paperNamed:@"A3 297 × 420 mm" width:11.69 height:16.54],
      [RDLPaperSize paperNamed:@"A5 148 × 210 mm" width:5.83 height:8.27],
    ];
  });
  return sizes;
}

- (BOOL)isLandscape {
  return self.pageWidth > self.pageHeight;
}

- (RDLPaperSize *)matchingStandardSize {
  // The shorter side against the paper's width, so a sheet turned on its side
  // is still that paper. Loose, because A4 in inches is not exact.
  CGFloat shorter = MIN(self.pageWidth, self.pageHeight), longer = MAX(self.pageWidth, self.pageHeight);
  for (RDLPaperSize *size in [RDLPage standardSizes]) {
    if (fabs(shorter - size.width) < 0.05 && fabs(longer - size.height) < 0.05)
      return size;
  }
  return nil;
}
@end

@implementation RDLReport

static void RDLAdoptItems(NSArray<RDLItem *> *items, RDLReport *report) {
  for (RDLItem *it in items) {
    it.report = report;
    RDLAdoptItems([it childItems], report);
  }
}

- (void)resolveDataSources {
  for (RDLDataSet *ds in self.dataSets)
    ds.dataSource = [self dataSourceNamed:ds.dataSourceName];
}

- (void)adoptItems {
  RDLAdoptItems(self.pageHeader.items, self);
  RDLAdoptItems(self.body.items, self);
  RDLAdoptItems(self.pageFooter.items, self);
}

@synthesize codeModule = _codeModule;

- (void)setCode:(NSString *)code {
  _code = [code copy];
  _codeModule = nil;
}

- (RDLCodeModule *)codeModule {
  if (_codeModule == nil &&
      [[_code stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] length])
    _codeModule = [RDLCodeModule moduleWithSource:_code];
  return _codeModule;
}

- (NSArray<NSString *> *)codeProblems {
  return [self codeModule].problems ?: @[];
}

- (NSArray<NSString *> *)codeFunctionNames {
  return [self codeModule].functionNames ?: @[];
}

+ (instancetype)emptyReportNamed:(NSString *)name {
  RDLReport *r = [[RDLReport alloc] init];
  r.name = name ?: @"Untitled";
  r.author = @"RDLDesigner";
  r.reportDescription = @"";
  r.width = 7.5;
  r.page = [[RDLPage alloc] init];
  // A new report is a body and nothing else, which is what a blank report is
  // in Report Builder: a header is something you add when you want one, and
  // one nobody asked for is half an inch of blank paper on every page. The
  // bands exist so that giving one a height is all it takes to add it; with no
  // height and nothing in them they are not written to the file at all.
  r.pageHeader = [[RDLBand alloc] init];
  // Said rather than assumed: MS-RDL's default is neither end, and a head
  // someone adds wants to print on every page.
  r.pageHeader.printOnFirstPage = YES;
  r.pageHeader.printOnLastPage = YES;
  r.body = [[RDLBand alloc] init];
  r.body.height = 4.0;
  r.pageFooter = [[RDLBand alloc] init];
  r.pageFooter.printOnFirstPage = YES;
  r.pageFooter.printOnLastPage = YES;
  // No data sources and no datasets: a new report has no data, and a source
  // that names no document is one nobody asked for. A dataset is a query into
  // a source, so the source comes first -- which is the order Report Builder
  // works in and what the designer now requires.
  r.dataSources = [NSMutableArray array];
  r.dataSets = [NSMutableArray array];
  r.parameters = [NSMutableArray array];
  r.embeddedImages = [NSMutableArray array];
  r.variables = [NSMutableArray array];
  r.warnings = [NSMutableArray array];
  return r;
}

- (RDLEmbeddedImage *)embeddedImageNamed:(NSString *)name {
  if ([name length] == 0)
    return nil;
  for (RDLEmbeddedImage *img in self.embeddedImages)
    if ([img.name caseInsensitiveCompare:name] == NSOrderedSame)
      return img;
  return nil;
}

// The dataset a name refers to, or nil when the report has none by it. The
// one place that search lives: the checker, the evaluator, the layout engine
// and the designer all need it, and each had grown its own copy. Names are
// matched exactly, the way RDL means them -- a lookup that forgave case would
// resolve a reference the report itself does not.
- (RDLParameter *)parameterNamed:(NSString *)name {
  if ([name length] == 0)
    return nil;
  for (RDLParameter *p in self.parameters)
    if ([p.name isEqualToString:name])
      return p;
  return nil;
}

- (RDLDataSource *)dataSourceNamed:(NSString *)name {
  if ([name length] == 0)
    return nil;
  for (RDLDataSource *source in self.dataSources)
    if ([source.name isEqualToString:name])
      return source;
  return nil;
}

- (RDLDataSet *)dataSetNamed:(NSString *)name {
  if ([name length] == 0)
    return nil;
  for (RDLDataSet *ds in self.dataSets)
    if ([ds.name isEqualToString:name])
      return ds;
  return nil;
}

static void RDLCollectTablixGroupNames(NSArray<RDLTablixMember *> *members, NSMutableSet<NSString *> *names) {
  for (RDLTablixMember *m in members) {
    if ([m.groupName length])
      [names addObject:m.groupName];
    RDLCollectTablixGroupNames(m.members, names);
  }
}

static void RDLCollectChartGroupNames(NSArray<RDLChartMember *> *members, NSMutableSet<NSString *> *names) {
  for (RDLChartMember *m in members) {
    if ([m.groupName length])
      [names addObject:m.groupName];
    RDLCollectChartGroupNames(m.members, names);
  }
}

- (RDLTablix *)tablixHoldingItem:(RDLItem *)item {
  RDLTablix *holder = nil;
  // Outer items come before what is inside them, so the last tablix holding
  // the item is the innermost.
  for (RDLItem *candidate in [self allItemsIncludingNested])
    if (candidate != item && [candidate isKindOfClass:[RDLTablix class]] &&
        [[candidate itemsIncludingNested] indexOfObjectIdenticalTo:item] != NSNotFound)
      holder = (RDLTablix *)candidate;
  return holder;
}

- (void)renameKeptPiecesOfElement:(NSString *)element from:(NSString *)was to:(NSString *)name {
  if ([element length] == 0 || [was length] == 0 || [name length] == 0 || [was isEqualToString:name] ||
      [_preservedNodes count] == 0)
    return;
  // A step is "LocalName[Name]#n": the element, the Name it carries, and which
  // of the siblings alike it is. Only the Name changes.
  NSString *from = [NSString stringWithFormat:@"%@[%@]#", element, was];
  NSString *to = [NSString stringWithFormat:@"%@[%@]#", element, name];
  NSMutableArray<RDLPreservedNode *> *renamed = [NSMutableArray array];
  for (RDLPreservedNode *kept in _preservedNodes) {
    NSMutableArray<NSString *> *path = [NSMutableArray array];
    BOOL touched = NO;
    for (NSString *step in kept.parentPath) {
      if ([step hasPrefix:from]) {
        [path addObject:[to stringByAppendingString:[step substringFromIndex:[from length]]]];
        touched = YES;
      } else {
        [path addObject:step];
      }
    }
    if (!touched) {
      [renamed addObject:kept];
      continue;
    }
    RDLPreservedNode *moved = [[RDLPreservedNode alloc] init];
    moved.parentPath = path;
    moved.kind = kept.kind;
    moved.name = kept.name;
    moved.value = kept.value;
    moved.attributes = kept.attributes;
    moved.children = kept.children;
    [renamed addObject:moved];
  }
  _preservedNodes = renamed;
}

- (NSSet<NSString *> *)scopeNames {
  NSMutableSet<NSString *> *names = [NSMutableSet set];
  for (RDLDataSet *ds in self.dataSets)
    if ([ds.name length])
      [names addObject:ds.name];
  for (RDLItem *item in [self allItemsIncludingNested]) {
    if (![item isKindOfClass:[RDLDataRegion class]])
      continue;
    if ([item.name length])
      [names addObject:item.name];
    if ([item isKindOfClass:[RDLTablix class]]) {
      RDLTablix *tablix = (RDLTablix *)item;
      RDLCollectTablixGroupNames(tablix.rowHierarchy.members, names);
      RDLCollectTablixGroupNames(tablix.columnHierarchy.members, names);
    } else if ([item isKindOfClass:[RDLChart class]]) {
      RDLChart *chart = (RDLChart *)item;
      RDLCollectChartGroupNames(chart.categoryMembers, names);
      RDLCollectChartGroupNames(chart.seriesMembers, names);
    }
  }
  return names;
}

+ (BOOL)bandKeySupportsBackground:(NSString *)bandKey {
  return [[self bandKeys] containsObject:bandKey];
}

+ (NSArray<NSString *> *)bandKeys {
  static NSArray *keys = nil;
  if (keys == nil)
    keys = @[ @"pageHeader", @"body", @"pageFooter" ];
  return keys;
}

// The bands that exist, in -bandKeys order. A bare RDLReport may not have all
// three yet, so this skips nils; pair -bandKeys with -bandWithKey: when you
// need the key alongside the band.
- (NSArray<RDLBand *> *)allBands {
  NSMutableArray *bands = [NSMutableArray array];
  for (NSString *k in [RDLReport bandKeys]) {
    RDLBand *b = [self bandWithKey:k];
    if (b)
      [bands addObject:b];
  }
  return bands;
}

- (RDLBand *)bandWithKey:(NSString *)key {
  if ([key isEqualToString:@"pageHeader"])
    return self.pageHeader;
  if ([key isEqualToString:@"pageFooter"])
    return self.pageFooter;
  return self.body;
}

- (NSArray<RDLItem *> *)allItems {
  NSMutableArray *a = [NSMutableArray array];
  [a addObjectsFromArray:self.pageHeader.items];
  [a addObjectsFromArray:self.body.items];
  [a addObjectsFromArray:self.pageFooter.items];
  return a;
}

// Rectangle contents come back as -childItems; tablix cells do not, because a
// cell's item is held by the cell rather than by the tablix, and the walks that
// use -childItems (adoption, the designer outline) want the items a person can
// see and move. So the tablix is opened here, once, rather than at every call
// site that needs the whole tree.
static void RDLCollectHeaderItems(NSArray<RDLTablixMember *> *members, NSMutableArray *into) {
  for (RDLTablixMember *m in members) {
    if (m.header.item)
      RDLCollectNestedItems(@[ m.header.item ], into);
    RDLCollectHeaderItems(m.members, into);
  }
}

void RDLCollectNestedItems(NSArray<RDLItem *> *items, NSMutableArray *into) {
  for (RDLItem *it in items) {
    [into addObject:it];
    RDLCollectNestedItems([it childItems], into);
    if ([it isKindOfClass:[RDLTablix class]]) {
      RDLTablix *tab = (RDLTablix *)it;
      for (RDLTablixRow *row in tab.tablixBody.rows)
        for (RDLTablixCell *cell in row.cells)
          if (cell.item)
            RDLCollectNestedItems(@[ cell.item ], into);
      for (NSArray<RDLTablixCell *> *cornerRow in tab.cornerRows)
        for (RDLTablixCell *cell in cornerRow)
          if (cell.item)
            RDLCollectNestedItems(@[ cell.item ], into);
      RDLCollectHeaderItems(tab.rowHierarchy.members, into);
      RDLCollectHeaderItems(tab.columnHierarchy.members, into);
    }
  }
}

static RDLTablixMember *RDLMemberNamedIn(NSArray<RDLTablixMember *> *members, NSString *name) {
  for (RDLTablixMember *m in members) {
    if ([m.groupName isEqualToString:name])
      return m;
    RDLTablixMember *inner = RDLMemberNamedIn(m.members, name);
    if (inner)
      return inner;
  }
  return nil;
}

- (RDLTablixMember *)tablixMemberNamed:(NSString *)name {
  if ([name length] == 0)
    return nil;
  for (RDLItem *item in [self allItemsIncludingNested]) {
    if (![item isKindOfClass:[RDLTablix class]])
      continue;
    RDLTablix *tablix = (RDLTablix *)item;
    RDLTablixMember *hit = RDLMemberNamedIn(tablix.rowHierarchy.members, name)
                               ?: RDLMemberNamedIn(tablix.columnHierarchy.members, name);
    if (hit)
      return hit;
  }
  return nil;
}

- (NSArray<RDLItem *> *)allItemsIncludingNested {
  NSMutableArray *a = [NSMutableArray array];
  RDLCollectNestedItems([self allItems], a);
  return a;
}

- (RDLTablixCell *)cellContainingItem:(RDLItem *)item tablix:(RDLTablix **)outTablix {
  if (item == nil)
    return nil;
  for (RDLItem *candidate in [self allItemsIncludingNested]) {
    if (![candidate isKindOfClass:[RDLTablix class]])
      continue;
    RDLTablix *tablix = (RDLTablix *)candidate;
    NSMutableArray<NSArray<RDLTablixCell *> *> *rows = [NSMutableArray arrayWithArray:tablix.cornerRows ?: @[]];
    for (RDLTablixRow *row in tablix.tablixBody.rows)
      [rows addObject:row.cells ?: @[]];
    for (NSArray<RDLTablixCell *> *row in rows)
      for (RDLTablixCell *cell in row)
        if (cell.item == item) {
          if (outTablix)
            *outTablix = tablix;
          return cell;
        }
  }
  if (outTablix)
    *outTablix = nil;
  return nil;
}

- (RDLItem *)itemNamed:(NSString *)name inBand:(RDLBand **)outBand {
  for (NSString *k in [RDLReport bandKeys]) {
    RDLBand *b = [self bandWithKey:k];
    for (RDLItem *it in b.items) {
      if ([it.name isEqualToString:name]) {
        if (outBand)
          *outBand = b;
        return it;
      }
    }
  }
  if (outBand)
    *outBand = nil;
  return nil;
}

@end

@implementation RDLLaidOutItem
- (NSString *)rdlElementName {
  return NSStringFromClass([self class]);
}
@end

@implementation RDLLaidOutRun
@end

@implementation RDLLaidOutParagraph
- (instancetype)init {
  if ((self = [super init]))
    _runs = [NSMutableArray array];
  return self;
}
@end

@implementation RDLLaidOutTextbox
- (NSString *)rdlElementName {
  return @"Textbox";
}
@end

@implementation RDLLaidOutLine
- (NSString *)rdlElementName {
  return @"Line";
}
@end

@implementation RDLLaidOutRectangle
- (NSString *)rdlElementName {
  return @"Rectangle";
}
@end

@implementation RDLLaidOutImage
- (NSString *)rdlElementName {
  return @"Image";
}
@end

@implementation RDLLaidOutChartSeries
@end

@implementation RDLLaidOutChart

// Every series' values in one flat list, for a renderer that only wants to
// know how big the numbers get.
- (NSArray<NSNumber *> *)values {
  NSMutableArray *out = [NSMutableArray array];
  for (RDLLaidOutChartSeries *s in _chartSeries)
    for (id v in s.values)
      [out addObject:v == [NSNull null] ? @0 : v];
  return out;
}


- (NSString *)rdlElementName {
  return @"Chart";
}

@end

@implementation RDLLaidOutPage
- (instancetype)init {
  self = [super init];
  if (self) {
    _items = [NSMutableArray array];
  }
  return self;
}
@end

RDLUnsupportedItemKind RDLUnsupportedItemKindFromString(NSString *s) {
  if ([s isEqualToString:@"GaugePanel"])
    return RDLUnsupportedItemKindGaugePanel;
  if ([s isEqualToString:@"Map"])
    return RDLUnsupportedItemKindMap;
  if ([s isEqualToString:@"CustomReportItem"])
    return RDLUnsupportedItemKindCustomReportItem;
  return RDLUnsupportedItemKindUnspecified;
}

NSString *RDLStringFromUnsupportedItemKind(RDLUnsupportedItemKind kind) {
  switch (kind) {
  case RDLUnsupportedItemKindGaugePanel:
    return @"GaugePanel";
  case RDLUnsupportedItemKindMap:
    return @"Map";
  case RDLUnsupportedItemKindCustomReportItem:
    return @"CustomReportItem";
  case RDLUnsupportedItemKindUnspecified:
    return nil;
  }
  return nil;
}

@implementation RDLUnsupportedItem
- (NSString *)rdlElementName {
  return RDLStringFromUnsupportedItemKind(_kind) ?: @"CustomReportItem";
}
@end

NSArray<RDLItem *> *RDLItemsInPaintOrder(NSArray<RDLItem *> *items) {
  return [items sortedArrayWithOptions:NSSortStable
                       usingComparator:^NSComparisonResult(RDLItem *a, RDLItem *b) {
                         if (a.zIndex < b.zIndex)
                           return NSOrderedAscending;
                         if (a.zIndex > b.zIndex)
                           return NSOrderedDescending;
                         return NSOrderedSame;
                       }];
}

static NSMutableArray<RDLItem *> *RDLListHolding(NSMutableArray<RDLItem *> *list, RDLItem *item) {
  for (RDLItem *it in list) {
    if (it == item)
      return list;
    if ([it isKindOfClass:[RDLRectangle class]]) {
      NSMutableArray *inside = RDLListHolding([(RDLRectangle *)it items], item);
      if (inside)
        return inside;
    }
  }
  return nil;
}

@implementation RDLReport (RDLItemLists)

- (NSMutableArray<RDLItem *> *)itemListContainingItem:(RDLItem *)item {
  if (item == nil)
    return nil;
  for (RDLBand *band in [self allBands]) {
    NSMutableArray *list = RDLListHolding(band.items, item);
    if (list)
      return list;
  }
  return nil;
}

@end
