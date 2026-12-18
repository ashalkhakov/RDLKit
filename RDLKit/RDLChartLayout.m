/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// A chart laid out for its data: its groups, series, labels and axes.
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

// Group `rows` by one chart hierarchy's groups, outermost first: a bucket for
// each inner group within each outer one, in the order the rows first bring
// them, labelled with each level's label. With no grouping there is a single
// bucket holding everything, which is what an ungrouped series wants.
static void RDLGroupChartLevel(NSArray *rows, NSArray<RDLChartMember *> *members, NSUInteger level, NSString *key,
                               NSArray<NSString *> *path, RDLChartBuckets *out, RDLEvalScope *scope) {
  if (level == [members count]) {
    [out.keys addObject:key];
    out.rows[key] = [rows mutableCopy];
    out.labels[key] = [path lastObject] ?: @"";
    out.paths[key] = path;
    return;
  }
  RDLChartMember *member = members[level];
  NSMutableArray<NSString *> *order = [NSMutableArray array];
  NSMutableDictionary<NSString *, NSMutableArray *> *groups = [NSMutableDictionary dictionary];
  NSMutableDictionary<NSString *, NSString *> *labels = [NSMutableDictionary dictionary];
  RDLTextComparer *text = [RDLTextComparer comparerInScope:scope];
  for (id row in rows) {
    NSMutableString *groupKey = [NSMutableString string];
    for (RDLValue *e in member.groupExpressions) {
      [groupKey appendString:RDLGroupKeyOf(RDLEvalRow(e, row, scope), text)];
      [groupKey appendString:@"\x1f"];
    }
    NSMutableArray *bucket = groups[groupKey];
    if (bucket == nil) {
      bucket = [NSMutableArray array];
      groups[groupKey] = bucket;
      [order addObject:groupKey];
      // The label is whatever the report asked for, or the group value itself.
      RDLValue *label = member.label ?: member.groupExpressions[0];
      labels[groupKey] = RDLAsStr(RDLEvalRow(label, row, scope));
    }
    [bucket addObject:row];
  }
  // The member's SortExpressions put its instances in their order, each key
  // worked out in the instance's scope, as a tablix group's are.
  if ([member.sortExpressions count] && [order count] > 1) {
    NSMutableArray *parts = [NSMutableArray array];
    for (NSString *groupKey in order)
      [parts addObject:groups[groupKey]];
    NSMutableArray<NSString *> *sorted = [NSMutableArray array];
    for (NSArray *part in RDLSortParts(parts, member.sortExpressions, member.groupName, scope))
      [sorted addObject:order[[parts indexOfObjectIdenticalTo:part]]];
    order = sorted;
  }
  for (NSString *groupKey in order)
    RDLGroupChartLevel(groups[groupKey], members, level + 1, [NSString stringWithFormat:@"%@%@\x1e", key, groupKey],
                       [path arrayByAddingObject:labels[groupKey]], out, scope);
}

static RDLChartBuckets *RDLGroupForChart(NSArray *rows, NSArray<RDLChartMember *> *members, RDLEvalScope *scope) {
  RDLChartBuckets *out = [[RDLChartBuckets alloc] init];
  RDLGroupChartLevel(rows, members, 0, @"", @[], out, scope);
  return out;
}

// Evaluate one series expression over the rows of a single bucket. The rows go
// into the scope as a group so Sum/Avg/Count aggregate over exactly them.
static id RDLChartAggregate(RDLValue *value, NSArray *rows, RDLEvalScope *scope) {
  if (value == nil || [rows count] == 0)
    return [NSNull null];
  id v = [value evaluateInScope:[scope scopeBy:^(RDLEvalScope *in) {
    in.row = [rows firstObject];
    in.groupRows = rows;
  }]];
  if (v == nil || v == [NSNull null])
    return [NSNull null];
  if ([v isKindOfClass:[NSNumber class]])
    return v;
  NSString *text = RDLAsStr(v);
  return [text length] ? @([text doubleValue]) : [NSNull null];
}

// A readable axis step: 1, 2 or 5 times a power of ten, whichever gives
// roughly the number of gridlines asked for.
static double RDLNiceInterval(double span, NSInteger want) {
  if (span <= 0 || want <= 0)
    return 1;
  double raw = span / (double)want;
  double mag = pow(10, floor(log10(raw)));
  double norm = raw / mag;
  double step = norm <= 1 ? 1 : norm <= 2 ? 2 : norm <= 5 ? 5 : 10;
  return step * mag;
}

// Text evaluated over the rows of one data point.
static NSString *RDLChartText(RDLValue *value, NSArray *rows, RDLEvalScope *scope) {
  NSString *text = [value evaluateTextInScope:[scope scopeBy:^(RDLEvalScope *in) {
    in.row = [rows firstObject];
    in.groupRows = rows;
  }]];
  return text ?: @"";
}

// The chart keywords a label, tooltip or legend text may say, without the #.
// Case matters, as it does in SSRS.
typedef NS_ENUM(NSInteger, RDLChartKeyword) {
  RDLChartKeywordUnspecified = 0,
  RDLChartKeywordValY,
  RDLChartKeywordValX,
  RDLChartKeywordSeriesName,
  RDLChartKeywordAxisLabel,
  RDLChartKeywordIndex,
  RDLChartKeywordPercent,
  RDLChartKeywordTotal,
  RDLChartKeywordLegendText,
  RDLChartKeywordAvg,
  RDLChartKeywordMin,
  RDLChartKeywordMax,
  RDLChartKeywordFirst,
};
static const char *const kRDLChartKeywordNames[] = {
    "",      "VALY",  "VALX", "SERIESNAME", "AXISLABEL", "INDEX", "PERCENT",
    "TOTAL", "LEGENDTEXT", "AVG", "MIN",    "MAX",       "FIRST"};

static RDLChartKeyword RDLChartKeywordNamed(NSString *name) {
  NSInteger count = (NSInteger)(sizeof(kRDLChartKeywordNames) / sizeof(*kRDLChartKeywordNames));
  for (NSInteger i = 1; i < count; i++)
    if ([name isEqualToString:@(kRDLChartKeywordNames[i])])
      return (RDLChartKeyword)i;
  return RDLChartKeywordUnspecified;
}

// Replaces each chart keyword in `text` -- #VALY, or #PERCENT{P0} with a
// format after it -- by what `valueFor` says it is, formatted by the braces or
// by the keyword's own default. A # that starts no keyword is left as it is.
static NSString *RDLExpandChartKeywords(NSString *text, NSString *language,
                                        id (^valueFor)(RDLChartKeyword keyword, NSString **format)) {
  if ([text rangeOfString:@"#"].location == NSNotFound)
    return text;
  NSMutableString *out = [NSMutableString string];
  NSUInteger at = 0, length = [text length];
  while (at < length) {
    unichar c = [text characterAtIndex:at];
    if (c == '#') {
      NSUInteger end = at + 1;
      while (end < length) {
        unichar k = [text characterAtIndex:end];
        if (!((k >= 'A' && k <= 'Z') || (k >= '0' && k <= '9')))
          break;
        end++;
      }
      RDLChartKeyword keyword =
          RDLChartKeywordNamed([text substringWithRange:NSMakeRange(at + 1, end - at - 1)]);
      if (keyword != RDLChartKeywordUnspecified) {
        NSString *format = nil;
        if (end < length && [text characterAtIndex:end] == '{') {
          NSRange close = [text rangeOfString:@"}" options:0 range:NSMakeRange(end, length - end)];
          if (close.location != NSNotFound) {
            format = [text substringWithRange:NSMakeRange(end + 1, close.location - end - 1)];
            end = NSMaxRange(close);
          }
        }
        NSString *fallback = nil;
        id value = valueFor(keyword, &fallback);
        if (value != nil && value != [NSNull null])
          [out appendString:[RDLExpression formatValue:value
                                                format:[format length] ? format : fallback
                                              language:language]
                                ?: @""];
        at = end;
        continue;
      }
    }
    [out appendString:[NSString stringWithCharacters:&c length:1]];
    at++;
  }
  return out;
}

// The size RDL gives text that names none, which a label's FontSize is
// measured against.
static const CGFloat kRDLChartLabelDefaultPoints = 10.0;

// Each point's label for a series whose label is Visible: its Label evaluated
// over the point's rows with the keywords in it filled in, or its value in the
// label's Format. A point with no value has no label.
static void RDLLabelChartSeries(RDLLaidOutChartSeries *series, RDLChartDataLabel *label,
                                NSArray<NSString *> *categories, NSArray<NSArray *> *cellRows,
                                RDLEvalScope *scope) {
  if (!label.visible)
    return;
  RDLStyle *style = RDLResolveStyle(label.style, scope);
  series.labelPosition = label.position;
  if ([style.color length] && !RDLColorIsTransparent(style.color))
    series.labelColor = RDLHexFromColor(RDLColorFromHex(style.color));
  series.labelScale = style.fontSize ? [style.fontSize points] / kRDLChartLabelDefaultPoints : 1;
  series.labelBold = RDLFontWeightIsBold(style.fontWeight);
  double total = 0, minimum = 0, maximum = 0, first = 0;
  NSUInteger count = 0;
  for (id v in series.values) {
    if (![v isKindOfClass:[NSNumber class]])
      continue;
    double d = [v doubleValue];
    if (count == 0) {
      minimum = maximum = first = d;
    } else {
      minimum = MIN(minimum, d);
      maximum = MAX(maximum, d);
    }
    total += d;
    count++;
  }
  NSMutableArray<NSString *> *labels = [NSMutableArray array];
  for (NSUInteger i = 0; i < [series.values count]; i++) {
    id value = series.values[i];
    if (![value isKindOfClass:[NSNumber class]]) {
      [labels addObject:@""];
      continue;
    }
    NSString *text = nil;
    if (label.label != nil && !label.useValueAsLabel) {
      NSArray *rows = i < [cellRows count] ? cellRows[i] : @[];
      text = RDLExpandChartKeywords(
          RDLChartText(label.label, rows, scope), scope.language,
          ^id(RDLChartKeyword keyword, NSString **format) {
            switch (keyword) {
            case RDLChartKeywordValY:
              return value;
            case RDLChartKeywordValX:
              if (i < [series.xValues count])
                return series.xValues[i];
              return i < [categories count] ? categories[i] : @"";
            case RDLChartKeywordSeriesName:
            case RDLChartKeywordLegendText:
              return series.label ?: @"";
            case RDLChartKeywordAxisLabel:
              return i < [categories count] ? categories[i] : @"";
            case RDLChartKeywordIndex:
              return @(i);
            case RDLChartKeywordPercent:
              // A percentage with two decimals, as FormatPercent writes one.
              *format = @"P2";
              return @(total != 0 ? [value doubleValue] / total : 0);
            case RDLChartKeywordTotal:
              return @(total);
            case RDLChartKeywordAvg:
              return @(count ? total / (double)count : 0);
            case RDLChartKeywordMin:
              return @(minimum);
            case RDLChartKeywordMax:
              return @(maximum);
            case RDLChartKeywordFirst:
              return @(first);
            default:
              return nil;
            }
          });
    } else {
      text = [RDLExpression formatValue:value formatting:RDLFormattingOf(style, scope.language)];
    }
    [labels addObject:text ?: @""];
  }
  series.labels = labels;
}

// Chart text in a style, resolved for this chart.
static RDLChartTextStyle *RDLChartTextStyleFrom(RDLStyle *style, RDLEvalScope *scope) {
  RDLChartTextStyle *text = [[RDLChartTextStyle alloc] init];
  RDLStyle *s = RDLResolveStyle(style, scope);
  if (s.fontSize)
    text.scale = [s.fontSize points] / kRDLChartLabelDefaultPoints;
  if ([s.color length] && !RDLColorIsTransparent(s.color))
    text.color = RDLHexFromColor(RDLColorFromHex(s.color));
  text.weight = s.fontWeight;
  text.italic = s.fontStyle == RDLFontStyleItalic;
  text.fontFamily = [s.fontFamily length] ? s.fontFamily : nil;
  return text;
}

// A chart box's background and border colour in a style, nil where there is none.
static void RDLChartBoxColors(RDLStyle *style, RDLEvalScope *scope, NSString **fill, NSString **border) {
  RDLStyle *s = RDLResolveStyle(style, scope);
  *fill = [s.backgroundColor length] && !RDLColorIsTransparent(s.backgroundColor)
              ? RDLHexFromColor(RDLColorFromHex(s.backgroundColor))
              : nil;
  RDLBorder *b = s.border;
  *border = b && b.style != RDLBorderStyleUnspecified && b.style != RDLBorderStyleNone
                ? RDLHexFromColor(RDLColorFromHex([b.color length] ? b.color : @"#000000"))
                : nil;
}

// A colour as the chart renderer takes one, "#rrggbb"; nil for none or Transparent.
static NSString *RDLChartColorHex(NSString *color) {
  return [color length] && !RDLColorIsTransparent(color) ? RDLHexFromColor(RDLColorFromHex(color)) : nil;
}

// A data point's Color, worked out over the point's own rows.
static NSString *RDLChartPointColor(RDLStyle *style, NSArray *rows, RDLEvalScope *scope) {
  RDLEvalScope *pointScope = [scope scopeBy:^(RDLEvalScope *in) {
    in.row = [rows firstObject];
    in.groupRows = rows;
  }];
  return RDLChartColorHex(RDLResolveStyle(style, pointScope).color);
}

// The shapes Auto gives the series in turn.
static const RDLChartMarkerType kRDLChartAutoMarkers[] = {
    RDLChartMarkerTypeSquare, RDLChartMarkerTypeCircle, RDLChartMarkerTypeDiamond,
    RDLChartMarkerTypeTriangle, RDLChartMarkerTypeCross, RDLChartMarkerTypeStar4,
    RDLChartMarkerTypeStar5, RDLChartMarkerTypeStar6, RDLChartMarkerTypeStar10};

// ChartMarker/Size when a marker names none.
static const CGFloat kRDLChartMarkerPoints = 3.75;

// A positive number an axis names, or `fallback` when it names none.
static double RDLChartNumber(RDLValue *value, RDLEvalScope *scope, double fallback) {
  id v = [value evaluateInScope:scope];
  double d = [v respondsToSelector:@selector(doubleValue)] ? [v doubleValue] : 0;
  return d > 0 ? d : fallback;
}

// An axis' lines and marks as they are drawn, `step` being its own interval.
// Tick marks with no Type are outside, minor ones none; an axis leaves a margin
// unless it says False, and always when something on it is a bar, which needs
// the room.
static RDLLaidOutChartAxis *RDLLaidOutAxis(RDLChartAxis *axis, double step, BOOL banded, RDLEvalScope *scope) {
  RDLLaidOutChartAxis *out = [[RDLLaidOutChartAxis alloc] init];
  out.majorGridLines = axis.showMajorGridLines;
  out.minorGridLines = axis.showMinorGridLines;
  out.majorGridInterval = RDLChartNumber(axis.majorGridLinesInterval, scope, step);
  out.minorGridInterval = RDLChartNumber(axis.minorGridLinesInterval, scope, step);
  out.majorGridColor = RDLChartColorHex(RDLResolveStyle(axis.majorGridLinesStyle, scope).border.color);
  out.minorGridColor = RDLChartColorHex(RDLResolveStyle(axis.minorGridLinesStyle, scope).border.color);
  out.majorTickMarks =
      axis.majorTickMarks == RDLChartTickMarksUnspecified ? RDLChartTickMarksOutside : axis.majorTickMarks;
  out.minorTickMarks =
      axis.minorTickMarks == RDLChartTickMarksUnspecified ? RDLChartTickMarksNone : axis.minorTickMarks;
  out.majorTickInterval = RDLChartNumber(axis.majorTickMarksInterval, scope, step);
  out.minorTickInterval = RDLChartNumber(axis.minorTickMarksInterval, scope, step);
  out.majorTickLength = (CGFloat)RDLChartNumber(axis.majorTickMarksLength, scope, 1);
  out.minorTickLength = (CGFloat)RDLChartNumber(axis.minorTickMarksLength, scope, 1);
  out.margin = banded || axis.margin != RDLChartAxisMarginFalse;
  out.labelInterval = RDLChartNumber(axis.labelInterval, scope, 0);
  return out;
}

// A value axis over the series plotted against it. An explicit Minimum and
// Maximum win; otherwise the scale is taken from the data -- from the stacked
// total rather than the tallest single series when the series are piled up --
// and its ends are rounded out to whole steps so the labels are readable
// numbers, written in the axis' Format when it names one.
static RDLLaidOutChartAxis *RDLLaidOutValueAxis(RDLChartAxis *axis, NSArray<RDLLaidOutChartSeries *> *series,
                                                NSUInteger categoryCount, RDLChartSubtype subtype,
                                                RDLEvalScope *scope) {
  BOOL stacked = subtype == RDLChartSubtypeStacked || subtype == RDLChartSubtypePercentStacked;
  double lo = 0, hi = 0;
  BOOL any = NO;
  for (NSUInteger i = 0; i < categoryCount; i++) {
    double stack = 0;
    for (RDLLaidOutChartSeries *s in series) {
      if (i >= [s.values count] || s.values[i] == [NSNull null])
        continue;
      double v = [s.values[i] doubleValue];
      any = YES;
      if (stacked) {
        stack += v;
      } else {
        if (v > hi) hi = v;
        if (v < lo) lo = v;
      }
    }
    // A range's, a stock's or a candle's other values count too.
    for (RDLLaidOutChartSeries *s in series)
      for (NSArray *extra in @[ s.highValues ?: @[], s.lowValues ?: @[], s.startValues ?: @[], s.endValues ?: @[] ])
        if (i < [extra count] && extra[i] != [NSNull null]) {
          double v = [extra[i] doubleValue];
          any = YES;
          hi = MAX(hi, v);
          lo = MIN(lo, v);
        }
    if (stacked && stack > hi)
      hi = stack;
    if (stacked && stack < lo)
      lo = stack;
  }
  if (subtype == RDLChartSubtypePercentStacked) {
    lo = 0;
    hi = 100;
  } else if (!any) {
    hi = 1;
  }
  id explicitMin = [axis.minimum evaluateInScope:scope];
  id explicitMax = [axis.maximum evaluateInScope:scope];
  if ([explicitMin respondsToSelector:@selector(doubleValue)] && [RDLAsStr(explicitMin) length])
    lo = [explicitMin doubleValue];
  if ([explicitMax respondsToSelector:@selector(doubleValue)] && [RDLAsStr(explicitMax) length])
    hi = [explicitMax doubleValue];
  if (hi <= lo)
    hi = lo + 1;
  double interval = RDLNiceInterval(hi - lo, 5);
  id explicitStep = [axis.majorInterval evaluateInScope:scope];
  if ([explicitStep respondsToSelector:@selector(doubleValue)] && [explicitStep doubleValue] > 0)
    interval = [explicitStep doubleValue];
  RDLLaidOutChartAxis *out = RDLLaidOutAxis(axis, interval, NO, scope);
  out.minimum = interval > 0 ? floor(lo / interval) * interval : lo;
  out.maximum = interval > 0 ? ceil(hi / interval) * interval : hi;
  out.interval = interval;
  RDLStyle *axisStyle = RDLResolveStyle(axis.style, scope);
  NSString *axisFormat = axisStyle.format;
  if ([axisFormat length] && interval > 0) {
    NSMutableArray<NSString *> *labels = [NSMutableArray array];
    for (double v = out.minimum; v <= out.maximum + 1e-9; v += interval)
      [labels addObject:[RDLExpression formatValue:@(v) formatting:RDLFormattingOf(axisStyle, scope.language)] ?: @""];
    out.labels = labels;
  }
  out.hidden = axis.hidden;
  out.opposite = axis.location == RDLChartAxisLocationOpposite;
  out.title = [axis.title evaluateTextInScope:scope];
  out.text = RDLChartTextStyleFrom(axis.style, scope);
  out.titleText = RDLChartTextStyleFrom(axis.titleStyle, scope);
  out.titlePosition = axis.titlePosition;
  return out;
}

void RDLLayOutChart(RDLChart *chart, RDLLaidOutChart *lc, RDLEvalScope *scope) {
  lc.language = scope.language;
  lc.chartType = chart.chartType != RDLChartTypeUnspecified ? chart.chartType : RDLChartTypeColumn;
  lc.subtype = chart.subtype != RDLChartSubtypeUnspecified ? chart.subtype : RDLChartSubtypePlain;
  lc.title = [chart.chartTitle evaluateTextInScope:scope];
  lc.categoryAxisTitle = [chart.categoryAxis.title evaluateTextInScope:scope];
  lc.valueAxisTitle = [chart.valueAxis.title evaluateTextInScope:scope];
  lc.categoryAxisHidden = chart.categoryAxis.hidden;
  lc.valueAxisHidden = chart.valueAxis.hidden;
  lc.legendHidden = chart.legendHidden;
  // RightTop when the legend names no Position, as the spec says.
  lc.legendPosition = chart.legendPosition != RDLChartLegendPositionUnspecified
                          ? chart.legendPosition
                          : RDLChartLegendPositionRightTop;
  lc.legendLayout = chart.legendLayout;
  lc.titlePosition = chart.titlePosition;
  lc.categoryAxisTitlePosition = chart.categoryAxis.titlePosition;
  lc.valueAxisTitlePosition = chart.valueAxis.titlePosition;
  lc.legendText = RDLChartTextStyleFrom(chart.legendStyle, scope);
  lc.titleText = RDLChartTextStyleFrom(chart.titleStyle, scope);
  lc.categoryAxisText = RDLChartTextStyleFrom(chart.categoryAxis.style, scope);
  lc.valueAxisText = RDLChartTextStyleFrom(chart.valueAxis.style, scope);
  lc.categoryAxisTitleText = RDLChartTextStyleFrom(chart.categoryAxis.titleStyle, scope);
  lc.valueAxisTitleText = RDLChartTextStyleFrom(chart.valueAxis.titleStyle, scope);
  NSString *fill = nil, *border = nil;
  RDLChartBoxColors(chart.legendStyle, scope, &fill, &border);
  lc.legendFill = fill;
  lc.legendBorder = border;
  RDLChartBoxColors(chart.titleStyle, scope, &fill, &border);
  lc.titleFill = fill;
  lc.titleBorder = border;

  RDLDataSet *ds = [scope.report dataSetNamed:chart.dataSetName];
  NSArray *rows = ds.rows ?: @[];
  rows = RDLApplyFilters(rows, chart.filters, scope);
  rows = RDLApplySort(rows, chart.sortExpressions, scope);
  if (ds)
    scope = [scope scopeBy:^(RDLEvalScope *in) { in.dataSet = ds; }];
  // ChartNoDataMessage, said in place of the plot when there are no rows to draw.
  if ([rows count] == 0 && chart.noDataMessage != nil && !chart.noDataMessageHidden) {
    lc.noDataMessage = [chart.noDataMessage evaluateTextInScope:scope] ?: @"";
    lc.noDataMessageText = RDLChartTextStyleFrom(chart.noDataMessageStyle, scope);
    lc.noDataMessagePosition = chart.noDataMessagePosition;
    RDLChartBoxColors(chart.noDataMessageStyle, scope, &fill, &border);
    lc.noDataMessageFill = fill;
    lc.noDataMessageBorder = border;
  }

  RDLChartBuckets *cats = RDLGroupForChart(rows, [chart categoryGroups], scope);
  RDLChartBuckets *sers = RDLGroupForChart(rows, [chart seriesGroups], scope);

  NSMutableArray *categories = [NSMutableArray array];
  for (NSString *key in cats.keys)
    [categories addObject:cats.labels[key] ?: @""];
  lc.categories = categories;
  NSMutableArray<NSArray<NSString *> *> *categoryPaths = [NSMutableArray array];
  for (NSString *key in cats.keys)
    [categoryPaths addObject:cats.paths[key] ?: @[]];
  lc.categoryPaths = categoryPaths;

  // The palette the series and pie slices take their colours from: a named one,
  // or for Custom the chart's own colours -- white when it gives none, as the
  // spec has it.
  NSArray<NSString *> *palette = RDLColorsForChartPalette(chart.palette);
  if (chart.palette == RDLChartPaletteCustom) {
    NSMutableArray<NSString *> *custom = [NSMutableArray array];
    for (RDLValue *color in chart.customPaletteColors) {
      NSString *hex = RDLChartColorHex([color evaluateTextInScope:scope]);
      if (hex)
        [custom addObject:hex];
    }
    palette = custom;
  }
  if ([palette count] == 0)
    palette = @[ @"#ffffff" ];
  NSMutableArray<RDLLaidOutChartSeries *> *drawn = [NSMutableArray array];
  // One drawn series per (series definition x series grouping key), which is
  // how a single <ChartSeries> over a grouping becomes several lines.
  for (RDLChartSeries *def in chart.series) {
    for (NSString *sKey in sers.keys) {
      NSSet *sRows = [NSSet setWithArray:sers.rows[sKey] ?: @[]];
      RDLLaidOutChartSeries *out = [[RDLLaidOutChartSeries alloc] init];
      // A series of nested groups is named by every group's label, outermost first.
      NSString *seriesLabel = [sers.paths[sKey] componentsJoinedByString:@" - "];
      out.label = [seriesLabel length] ? seriesLabel : (def.name ?: @"");
      NSString *seriesColor = RDLChartColorHex(RDLResolveStyle(def.style, scope).color);
      out.color = seriesColor ?: palette[[drawn count] % [palette count]];
      out.type = def.type != RDLChartTypeUnspecified ? def.type : lc.chartType;
      out.subtype = def.type != RDLChartTypeUnspecified ? def.subtype : lc.subtype;
      // Against the axis its ValueAxisName names, or the first.
      NSUInteger axisIndex = [chart indexOfValueAxisNamed:def.valueAxisName];
      out.valueAxisIndex = axisIndex == NSNotFound ? 0 : axisIndex;
      // The series' marker: its data points', or its own; Auto the next shape
      // for each series drawn.
      RDLChartMarker *marker = def.marker ?: def.seriesMarker;
      RDLChartMarkerType markerType = marker.type != RDLChartMarkerTypeUnspecified ? marker.type : RDLChartMarkerTypeNone;
      if (markerType == RDLChartMarkerTypeAuto)
        markerType = kRDLChartAutoMarkers[[drawn count] % (sizeof(kRDLChartAutoMarkers) / sizeof(*kRDLChartAutoMarkers))];
      out.markerType = markerType;
      RDLLength *markerSize = marker.size ? [RDLLength lengthFromString:[marker.size evaluateTextInScope:scope]] : nil;
      out.markerSize = markerSize && [markerSize points] > 0 ? [markerSize points] : kRDLChartMarkerPoints;
      out.markerColor = RDLChartColorHex(RDLResolveStyle(marker.style, scope).color);
      NSMutableArray *sizeValues = def.size && out.type == RDLChartTypeBubble ? [NSMutableArray array] : nil;
      NSMutableArray *values = [NSMutableArray array];
      NSMutableArray *xValues = def.x ? [NSMutableArray array] : nil;
      // A range's high -- its Y when it names no High -- and low, which is 0 when
      // it names none, as the spec says; a stock's or candlestick's open and
      // close where it gives them.
      BOOL ranged = RDLChartTypeIsRange(out.type);
      NSMutableArray *highValues = ranged ? [NSMutableArray array] : nil;
      NSMutableArray *lowValues = ranged ? [NSMutableArray array] : nil;
      NSMutableArray *startValues = ranged && def.start ? [NSMutableArray array] : nil;
      NSMutableArray *endValues = ranged && def.end ? [NSMutableArray array] : nil;
      NSMutableArray<NSArray *> *cellRows = [NSMutableArray array];
      NSMutableArray<NSString *> *pointColors = [NSMutableArray array];
      for (NSString *cKey in cats.keys) {
        // The rows in this category that also belong to this series.
        NSMutableArray *cell = [NSMutableArray array];
        for (NSDictionary *row in cats.rows[cKey])
          if ([sRows containsObject:row])
            [cell addObject:row];
        [cellRows addObject:cell];
        [pointColors addObject:(def.pointStyle ? RDLChartPointColor(def.pointStyle, cell, scope) : nil) ?: @""];
        [values addObject:RDLChartAggregate(def.value ?: (ranged ? def.high : nil), cell, scope)];
        if (xValues)
          [xValues addObject:RDLChartAggregate(def.x, cell, scope)];
        if (sizeValues)
          [sizeValues addObject:RDLChartAggregate(def.size, cell, scope)];
        if (ranged) {
          [highValues addObject:RDLChartAggregate(def.high ?: def.value, cell, scope)];
          [lowValues addObject:def.low ? RDLChartAggregate(def.low, cell, scope) : [cell count] ? @0 : [NSNull null]];
          [startValues addObject:RDLChartAggregate(def.start, cell, scope)];
          [endValues addObject:RDLChartAggregate(def.end, cell, scope)];
        }
      }
      out.values = values;
      out.xValues = xValues;
      out.sizeValues = sizeValues;
      out.highValues = highValues;
      out.lowValues = lowValues;
      out.startValues = startValues;
      out.endValues = endValues;
      RDLLabelChartSeries(out, def.dataLabel ?: def.seriesDataLabel, categories, cellRows, scope);
      // Each point's colour: its data point's own, or a pie slice's from the
      // palette, one a slice, or the series'. A series whose points are
      // coloured one by one and which says nothing itself shows its first
      // point's colour in the legend.
      BOOL slices = out.type == RDLChartTypePie || out.type == RDLChartTypeDoughnut || out.type == RDLChartTypeFunnel ||
                    out.type == RDLChartTypePyramid;
      NSMutableArray<NSString *> *colors = [NSMutableArray array];
      for (NSUInteger i = 0; i < [pointColors count]; i++)
        [colors addObject:[pointColors[i] length] ? pointColors[i]
                          : slices               ? palette[i % [palette count]]
                                                 : out.color];
      out.colors = colors;
      if (seriesColor == nil && !slices)
        for (NSString *color in pointColors)
          if ([color length]) {
            out.color = color;
            break;
          }
      [drawn addObject:out];
    }
  }
  lc.chartSeries = drawn;

  // Each value axis' scale, over the series plotted against it.
  NSMutableArray<NSMutableArray<RDLLaidOutChartSeries *> *> *onAxis = [NSMutableArray array];
  for (NSUInteger a = 0; a <= [chart.secondaryValueAxes count]; a++)
    [onAxis addObject:[NSMutableArray array]];
  for (RDLLaidOutChartSeries *s in drawn)
    [onAxis[s.valueAxisIndex] addObject:s];
  RDLLaidOutChartAxis *primaryAxis =
      RDLLaidOutValueAxis(chart.valueAxis, onAxis[0], [categories count], lc.subtype, scope);
  lc.valueAxis = primaryAxis;
  lc.axisMinimum = primaryAxis.minimum;
  lc.axisMaximum = primaryAxis.maximum;
  lc.axisInterval = primaryAxis.interval;
  lc.valueAxisLabels = primaryAxis.labels;
  NSMutableArray<RDLLaidOutChartAxis *> *secondaryAxes = [NSMutableArray array];
  for (NSUInteger a = 0; a < [chart.secondaryValueAxes count]; a++)
    [secondaryAxes addObject:RDLLaidOutValueAxis(chart.secondaryValueAxes[a], onAxis[a + 1], [categories count],
                                                 lc.subtype, scope)];
  lc.secondaryValueAxes = secondaryAxes;
  // Each axis' lines and marks: the value axis counts in values from its
  // Interval, the category axis in categories, one apart unless it says.
  BOOL banded = NO;
  for (RDLLaidOutChartSeries *s in drawn)
    if (s.type == RDLChartTypeColumn || s.type == RDLChartTypeBar ||
        (RDLChartTypeIsRange(s.type) && s.type != RDLChartTypeRange))
      banded = YES;
  // Scatter and bubble series with X values put their points by them, on a
  // category axis that is a scale of numbers like the value axis -- honouring
  // its Minimum, Maximum and Interval -- rather than one place per category.
  BOOL scalar = [drawn count] > 0;
  double xLo = 0, xHi = 0;
  BOOL anyX = NO;
  for (RDLLaidOutChartSeries *s in drawn) {
    if ((s.type != RDLChartTypeScatter && s.type != RDLChartTypeBubble) || s.xValues == nil) {
      scalar = NO;
      break;
    }
    for (id x in s.xValues) {
      if (![x isKindOfClass:[NSNumber class]])
        continue;
      double d = [x doubleValue];
      xLo = anyX ? MIN(xLo, d) : d;
      xHi = anyX ? MAX(xHi, d) : d;
      anyX = YES;
    }
  }
  double categoryStep = RDLChartNumber(chart.categoryAxis.majorInterval, scope, 1);
  if (scalar && anyX) {
    id xMin = [chart.categoryAxis.minimum evaluateInScope:scope];
    id xMax = [chart.categoryAxis.maximum evaluateInScope:scope];
    if ([xMin respondsToSelector:@selector(doubleValue)] && [RDLAsStr(xMin) length])
      xLo = [xMin doubleValue];
    if ([xMax respondsToSelector:@selector(doubleValue)] && [RDLAsStr(xMax) length])
      xHi = [xMax doubleValue];
    if (xHi <= xLo)
      xHi = xLo + 1;
    double xStep = RDLChartNumber(chart.categoryAxis.majorInterval, scope, RDLNiceInterval(xHi - xLo, 5));
    lc.scalarCategories = YES;
    lc.xMinimum = floor(xLo / xStep) * xStep;
    lc.xMaximum = ceil(xHi / xStep) * xStep;
    lc.xInterval = xStep;
    categoryStep = xStep;
  }
  lc.categoryAxis = RDLLaidOutAxis(chart.categoryAxis, categoryStep, banded, scope);
}
