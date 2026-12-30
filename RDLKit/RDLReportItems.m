/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLReport.h"
#import "RDLCode.h"
#import "RDLReportInternal.h"


@implementation RDLItem

- (NSArray<RDLItem *> *)itemsIncludingNested {
  NSMutableArray *items = [NSMutableArray array];
  RDLCollectNestedItems(@[ self ], items);
  return items;
}

- (instancetype)init {
  self = [super init];
  if (self)
    _style = [RDLStyle defaultStyle];
  return self;
}

- (NSString *)rdlElementName {
  return NSStringFromClass([self class]);
}

- (NSArray<RDLItem *> *)childItems {
  return @[];
}

- (NSString *)description {
  return [NSString stringWithFormat:@"<%@ %@>", NSStringFromClass([self class]), _name];
}

@end

@implementation RDLTextbox

- (instancetype)init {
  self = [super init];
  if (self)
    // MS-RDL: a textbox that says nothing does not grow.
    _canGrow = NO;
  return self;
}

- (NSString *)rdlElementName {
  return @"Textbox";
}

- (NSArray<RDLLaidOutParagraph *> *)paragraphsAsWritten {
  return [self paragraphsShowing:^NSString *(RDLValue *value) { return value.source; }];
}

- (NSArray<RDLLaidOutParagraph *> *)paragraphsAsDesigned {
  return [self paragraphsShowing:^NSString *(RDLValue *value) { return value.placeholder; }];
}

- (NSArray<RDLLaidOutParagraph *> *)paragraphsShowing:(NSString * (^)(RDLValue *))show {
  if (self.paragraphs == nil)
    return nil;
  NSMutableArray<RDLLaidOutParagraph *> *out = [NSMutableArray array];
  for (RDLParagraph *para in self.paragraphs) {
    RDLLaidOutParagraph *shown = [[RDLLaidOutParagraph alloc] init];
    shown.style = para.style;
    [shown takeLayoutFrom:para];
    for (RDLTextRun *run in para.runs) {
      RDLLaidOutRun *text = [[RDLLaidOutRun alloc] init];
      text.text = show(run.value);
      text.style = run.style;
      [shown.runs addObject:text];
    }
    [out addObject:shown];
  }
  return out;
}

- (NSString *)textAsWritten {
  return [self textShowing:^NSString *(RDLValue *value) { return value.source; }];
}

- (NSString *)textAsDesigned {
  return [self textShowing:^NSString *(RDLValue *value) { return value.placeholder; }];
}

- (NSString *)textShowing:(NSString * (^)(RDLValue *))show {
  if (self.paragraphs == nil)
    return (self.value ? show(self.value) : nil) ?: @"";
  NSMutableArray<NSString *> *lines = [NSMutableArray array];
  for (RDLParagraph *para in self.paragraphs) {
    NSMutableString *line = [NSMutableString string];
    for (RDLTextRun *run in para.runs)
      [line appendString:(run.value ? show(run.value) : nil) ?: @""];
    [lines addObject:line];
  }
  return [lines componentsJoinedByString:@"\n"];
}

@end

@implementation RDLLine
- (NSString *)rdlElementName {
  return @"Line";
}
@end

@implementation RDLRectangle

- (instancetype)init {
  self = [super init];
  if (self)
    _items = [NSMutableArray array];
  return self;
}

- (NSString *)rdlElementName {
  return @"Rectangle";
}

- (NSArray<RDLItem *> *)childItems {
  return _items ?: @[];
}

@end

@implementation RDLImage
- (NSString *)rdlElementName {
  return @"Image";
}
@end

@implementation RDLCustomProperty
+ (instancetype)propertyNamed:(NSString *)name value:(RDLValue *)value {
  RDLCustomProperty *property = [[self alloc] init];
  property.name = name;
  property.value = value;
  return property;
}

- (BOOL)isEqual:(id)other {
  if (![other isKindOfClass:[RDLCustomProperty class]])
    return NO;
  RDLCustomProperty *p = other;
  return [self.name isEqualToString:p.name] && (self.value == p.value || [self.value isEqual:p.value]);
}

- (NSUInteger)hash {
  return [self.name hash];
}
@end

@implementation RDLBarcode
- (NSString *)rdlElementName {
  return @"CustomReportItem";
}
@end

@implementation RDLSubreportParameter
@end

@implementation RDLSubreport

- (instancetype)init {
  self = [super init];
  if (self)
    _parameters = [NSMutableArray array];
  return self;
}

- (NSString *)rdlElementName {
  return @"Subreport";
}

@end

@implementation RDLDataRegion

- (instancetype)init {
  self = [super init];
  if (self) {
    _filters = [NSMutableArray array];
    _sortExpressions = [NSMutableArray array];
  }
  return self;
}

@end

@implementation RDLChartMember
- (instancetype)init {
  self = [super init];
  if (self) {
    _groupExpressions = [NSMutableArray array];
    _sortExpressions = [NSMutableArray array];
    _members = [NSMutableArray array];
  }
  return self;
}
@end

@implementation RDLChartAxis
- (instancetype)init {
  self = [super init];
  if (self) {
    _showMajorGridLines = YES;
    _majorTickMarks = RDLChartTickMarksOutside;
    _minorTickMarks = RDLChartTickMarksNone;
  }
  return self;
}
@end

@implementation RDLChartSeries
@end

@implementation RDLChart

- (instancetype)init {
  self = [super init];
  if (self) {
    _categoryMembers = [NSMutableArray array];
    _seriesMembers = [NSMutableArray array];
    _series = [NSMutableArray array];
    _categoryAxis = [[RDLChartAxis alloc] init];
    _valueAxis = [[RDLChartAxis alloc] init];
    _secondaryValueAxes = [NSMutableArray array];
    _customPaletteColors = [NSMutableArray array];
    // No default legend Position: the spec's default is top right, not the middle right.
  }
  return self;
}

- (NSString *)rdlElementName {
  return @"Chart";
}

static NSArray<RDLChartMember *> *RDLChartGroupChain(NSArray<RDLChartMember *> *members) {
  NSMutableArray<RDLChartMember *> *chain = [NSMutableArray array];
  for (RDLChartMember *m = [members firstObject]; [m.groupExpressions count]; m = [m.members firstObject])
    [chain addObject:m];
  return chain;
}

- (NSArray<RDLChartMember *> *)categoryGroups {
  return RDLChartGroupChain(self.categoryMembers);
}

- (NSArray<RDLChartMember *> *)seriesGroups {
  return RDLChartGroupChain(self.seriesMembers);
}

- (NSUInteger)indexOfValueAxisNamed:(NSString *)name {
  if ([name length] == 0 || [self.valueAxis.name isEqualToString:name])
    return 0;
  NSUInteger i = [self.secondaryValueAxes indexOfObjectPassingTest:^BOOL(RDLChartAxis *axis, NSUInteger idx, BOOL *stop) {
    return [axis.name isEqualToString:name];
  }];
  return i == NSNotFound ? NSNotFound : i + 1;
}

// None means Plain for a series with its own type; only one following the chart takes the chart's.
- (RDLChartType)typeOfSeries:(RDLChartSeries *)series {
  return series.type != RDLChartTypeUnspecified ? series.type : self.chartType;
}

- (RDLChartSubtype)subtypeOfSeries:(RDLChartSeries *)series {
  return series.type != RDLChartTypeUnspecified ? series.subtype : self.subtype;
}

#pragma mark - Designer conveniences

static NSString *RDLChartFieldOf(RDLValue *value) {
  return [value fieldRead] ?: [value source];
}

// Only the field: the nested groups, name and label are the file's and must survive.
static void RDLSetOutermostGroupField(NSMutableArray<RDLChartMember *> *members, NSString *field,
                                      NSString *chartName, NSString *suffix) {
  if ([field length] == 0) {
    [members removeAllObjects];
    return;
  }
  RDLValue *wanted = [RDLValue valueReadingField:field];
  RDLChartMember *m = [members firstObject];
  if (m == nil) {
    m = [[RDLChartMember alloc] init];
    [members addObject:m];
  }
  RDLValue *was = [m.groupExpressions firstObject];
  if ([m.groupExpressions count])
    m.groupExpressions[0] = wanted;
  else
    [m.groupExpressions addObject:wanted];
  // A label follows the field until it says something of its own.
  if (m.label == nil || (was != nil && [[m.label source] isEqualToString:[was source]]))
    m.label = wanted;
  // A named group keeps its name: an aggregate may name it as its scope.
  if ([m.groupName length] == 0)
    m.groupName = [NSString stringWithFormat:@"%@_%@", chartName ?: @"Chart", suffix];
}

- (NSString *)categoryField {
  RDLChartMember *m = [_categoryMembers firstObject];
  return [m.groupExpressions count] ? RDLChartFieldOf(m.groupExpressions[0]) : nil;
}

- (void)setCategoryField:(NSString *)field {
  RDLSetOutermostGroupField(_categoryMembers, field, self.name, @"Category");
}

- (NSString *)seriesField {
  RDLChartMember *m = [_seriesMembers firstObject];
  return [m.groupExpressions count] ? RDLChartFieldOf(m.groupExpressions[0]) : nil;
}

- (void)setSeriesField:(NSString *)field {
  RDLSetOutermostGroupField(_seriesMembers, field, self.name, @"Series");
}

- (NSString *)valueField {
  return [_series count] ? RDLChartFieldOf([_series[0] value]) : nil;
}

- (void)setValueField:(NSString *)field {
  if ([field length] == 0) {
    [_series removeAllObjects];
    return;
  }
  RDLChartSeries *s = [_series firstObject];
  if (s == nil) {
    s = [[RDLChartSeries alloc] init];
    s.name = [NSString stringWithFormat:@"%@_Series", self.name ?: @"Chart"];
    [_series addObject:s];
  }
  // A chart plots an aggregate over each category, not one row each.
  s.value = [RDLValue valueAggregating:@"Sum" field:field];
}

- (NSString *)title {
  return [_chartTitle source];
}

- (void)setTitle:(NSString *)title {
  _chartTitle = [RDLValue valueWithSource:title];
}

@end
