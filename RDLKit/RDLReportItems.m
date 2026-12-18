/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLReport.h"
#import "RDLCode.h"
#import "RDLReportInternal.h"

// The report items: text boxes, lines, rectangles, images, subreports, data
// regions and charts.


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

// Abstract: every concrete kind answers for itself.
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
  if (self.paragraphs == nil)
    return nil;
  NSMutableArray<RDLLaidOutParagraph *> *out = [NSMutableArray array];
  for (RDLParagraph *para in self.paragraphs) {
    RDLLaidOutParagraph *shown = [[RDLLaidOutParagraph alloc] init];
    shown.style = para.style;
    [shown takeLayoutFrom:para];
    for (RDLTextRun *run in para.runs) {
      RDLLaidOutRun *text = [[RDLLaidOutRun alloc] init];
      text.text = run.value.source;
      text.style = run.style;
      [shown.runs addObject:text];
    }
    [out addObject:shown];
  }
  return out;
}

- (NSString *)textAsWritten {
  if (self.paragraphs == nil)
    return self.value.source ?: @"";
  NSMutableArray<NSString *> *lines = [NSMutableArray array];
  for (RDLParagraph *para in self.paragraphs) {
    NSMutableString *line = [NSMutableString string];
    for (RDLTextRun *run in para.runs)
      [line appendString:run.value.source ?: @""];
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
    // No legend Position until one is named: the parser only sets what a file
    // says, so a default here was what every chart without one got -- the
    // middle of the right, where the spec puts it at the top right.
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

// A series with a type of its own has its own subtype too, none being Plain;
// only one that follows the chart takes the chart's.
- (RDLChartType)typeOfSeries:(RDLChartSeries *)series {
  return series.type != RDLChartTypeUnspecified ? series.type : self.chartType;
}

- (RDLChartSubtype)subtypeOfSeries:(RDLChartSeries *)series {
  return series.type != RDLChartTypeUnspecified ? series.subtype : self.subtype;
}

#pragma mark - Designer conveniences

// The field a single grouping is over, so the inspector can offer a field
// picker rather than make the user write "=Fields!X.Value" by hand. Reading
// and writing both go through the real members, which stay the only truth.
static NSString *RDLChartFieldOf(RDLValue *value) {
  return [value fieldRead] ?: [value source];
}

// What the outermost member of a hierarchy groups on. Only that: the groups
// nested inside it, its name and a label of its own are the file's, and
// rewriting the whole member is how editing one field used to drop them.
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
  // A label follows the field while it shows it, and is left alone once it
  // says something of its own.
  if (m.label == nil || (was != nil && [[m.label source] isEqualToString:[was source]]))
    m.label = wanted;
  // A group already named keeps its name: an aggregate may name it as its
  // scope, and renaming it would leave that expression pointing at nothing.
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
