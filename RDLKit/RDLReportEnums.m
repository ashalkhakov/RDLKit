/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLReport.h"
#import "RDLCode.h"
#import "RDLReportInternal.h"

// What RDLReport.h's enumerations are called in a file, the small chart
// classes, the chart palettes and the report unit's conversions.

#pragma mark - Enum <-> RDL wire strings

// One table per vocabulary, index 0 being the Unspecified case. Matching is
// case-insensitive because real .rdl files in the wild are inconsistent about
// it; writing always uses MS-RDL's own spelling.
static NSInteger RDLEnumFromString(NSString *s, const char *const *names, NSInteger count) {
  if ([s length] == 0)
    return 0;
  NSString *trimmed = [s stringByTrimmingCharactersInSet:
                              [NSCharacterSet whitespaceAndNewlineCharacterSet]];
  for (NSInteger i = 1; i < count; i++) {
    if ([trimmed caseInsensitiveCompare:@(names[i])] == NSOrderedSame)
      return i;
  }
  return 0;
}

// nil for Unspecified, so a caller can tell "write nothing" from "write a value".
static NSString *RDLStringFromEnum(NSInteger v, const char *const *names, NSInteger count) {
  if (v <= 0 || v >= count)
    return nil;
  return @(names[v]);
}

static const char *const kRDLBorderStyleNames[] = {"", "Default", "None", "Dotted", "Dashed", "Solid", "Double", "Groove", "Ridge", "Inset", "WindowInset", "Outset"};
static const NSInteger kRDLBorderStyleNamesCount = (NSInteger)(sizeof(kRDLBorderStyleNames) / sizeof(*kRDLBorderStyleNames));
RDLBorderStyle RDLBorderStyleFromString(NSString *s) {
  return (RDLBorderStyle)RDLEnumFromString(s, kRDLBorderStyleNames, kRDLBorderStyleNamesCount);
}
NSString *RDLStringFromBorderStyle(RDLBorderStyle v) {
  return RDLStringFromEnum(v, kRDLBorderStyleNames, kRDLBorderStyleNamesCount);
}

static const char *const kRDLFontWeightNames[] = {"", "Lighter", "Normal", "Bold", "Bolder", "100", "200", "300", "400", "500", "600", "700", "800", "900", "SemiBold", "Heavy", "ExtraBold"};
static const NSInteger kRDLFontWeightNamesCount = (NSInteger)(sizeof(kRDLFontWeightNames) / sizeof(*kRDLFontWeightNames));
RDLFontWeight RDLFontWeightFromString(NSString *s) {
  return (RDLFontWeight)RDLEnumFromString(s, kRDLFontWeightNames, kRDLFontWeightNamesCount);
}
NSString *RDLStringFromFontWeight(RDLFontWeight v) {
  return RDLStringFromEnum(v, kRDLFontWeightNames, kRDLFontWeightNamesCount);
}

static const char *const kRDLFontStyleNames[] = {"", "Normal", "Italic"};
static const NSInteger kRDLFontStyleNamesCount = (NSInteger)(sizeof(kRDLFontStyleNames) / sizeof(*kRDLFontStyleNames));
RDLFontStyle RDLFontStyleFromString(NSString *s) {
  return (RDLFontStyle)RDLEnumFromString(s, kRDLFontStyleNames, kRDLFontStyleNamesCount);
}
NSString *RDLStringFromFontStyle(RDLFontStyle v) {
  return RDLStringFromEnum(v, kRDLFontStyleNames, kRDLFontStyleNamesCount);
}

static const char *const kRDLTextAlignNames[] = {"", "General", "Left", "Center", "Right", "Justify"};
static const NSInteger kRDLTextAlignNamesCount = (NSInteger)(sizeof(kRDLTextAlignNames) / sizeof(*kRDLTextAlignNames));
RDLTextAlign RDLTextAlignFromString(NSString *s) {
  return (RDLTextAlign)RDLEnumFromString(s, kRDLTextAlignNames, kRDLTextAlignNamesCount);
}
NSString *RDLStringFromTextAlign(RDLTextAlign v) {
  return RDLStringFromEnum(v, kRDLTextAlignNames, kRDLTextAlignNamesCount);
}

static const char *const kRDLVerticalAlignNames[] = {"", "Top", "Middle", "Bottom"};
static const NSInteger kRDLVerticalAlignNamesCount = (NSInteger)(sizeof(kRDLVerticalAlignNames) / sizeof(*kRDLVerticalAlignNames));
RDLVerticalAlign RDLVerticalAlignFromString(NSString *s) {
  return (RDLVerticalAlign)RDLEnumFromString(s, kRDLVerticalAlignNames, kRDLVerticalAlignNamesCount);
}
NSString *RDLStringFromVerticalAlign(RDLVerticalAlign v) {
  return RDLStringFromEnum(v, kRDLVerticalAlignNames, kRDLVerticalAlignNamesCount);
}

static const char *const kRDLTextDecorationNames[] = {"", "None", "Underline", "Overline", "LineThrough"};
static const NSInteger kRDLTextDecorationNamesCount = (NSInteger)(sizeof(kRDLTextDecorationNames) / sizeof(*kRDLTextDecorationNames));
RDLTextDecoration RDLTextDecorationFromString(NSString *s) {
  return (RDLTextDecoration)RDLEnumFromString(s, kRDLTextDecorationNames, kRDLTextDecorationNamesCount);
}
NSString *RDLStringFromTextDecoration(RDLTextDecoration v) {
  return RDLStringFromEnum(v, kRDLTextDecorationNames, kRDLTextDecorationNamesCount);
}

static const char *const kRDLImageSourceNames[] = {"", "External", "Embedded", "Database"};
static const NSInteger kRDLImageSourceNamesCount = (NSInteger)(sizeof(kRDLImageSourceNames) / sizeof(*kRDLImageSourceNames));
RDLImageSource RDLImageSourceFromString(NSString *s) {
  return (RDLImageSource)RDLEnumFromString(s, kRDLImageSourceNames, kRDLImageSourceNamesCount);
}
NSString *RDLStringFromImageSource(RDLImageSource v) {
  return RDLStringFromEnum(v, kRDLImageSourceNames, kRDLImageSourceNamesCount);
}

static const char *const kRDLImageSizingNames[] = {"", "AutoSize", "Fit", "FitProportional", "Clip"};
static const NSInteger kRDLImageSizingNamesCount = (NSInteger)(sizeof(kRDLImageSizingNames) / sizeof(*kRDLImageSizingNames));
RDLImageSizing RDLImageSizingFromString(NSString *s) {
  return (RDLImageSizing)RDLEnumFromString(s, kRDLImageSizingNames, kRDLImageSizingNamesCount);
}
NSString *RDLStringFromImageSizing(RDLImageSizing v) {
  return RDLStringFromEnum(v, kRDLImageSizingNames, kRDLImageSizingNamesCount);
}

static const char *const kRDLPageBreakLocationNames[] = {"", "None", "Start", "End", "StartAndEnd", "Between"};
static const NSInteger kRDLPageBreakLocationNamesCount = (NSInteger)(sizeof(kRDLPageBreakLocationNames) / sizeof(*kRDLPageBreakLocationNames));
RDLPageBreakLocation RDLPageBreakLocationFromString(NSString *s) {
  return (RDLPageBreakLocation)RDLEnumFromString(s, kRDLPageBreakLocationNames, kRDLPageBreakLocationNamesCount);
}
NSString *RDLStringFromPageBreakLocation(RDLPageBreakLocation v) {
  return RDLStringFromEnum(v, kRDLPageBreakLocationNames, kRDLPageBreakLocationNamesCount);
}

static const char *const kRDLKeepWithGroupNames[] = {"", "None", "Before", "After"};
static const NSInteger kRDLKeepWithGroupNamesCount = (NSInteger)(sizeof(kRDLKeepWithGroupNames) / sizeof(*kRDLKeepWithGroupNames));
static const char *const kRDLLayoutDirectionNames[] = {"", "LTR", "RTL"};
static const NSInteger kRDLLayoutDirectionNamesCount = (NSInteger)(sizeof(kRDLLayoutDirectionNames) / sizeof(*kRDLLayoutDirectionNames));
RDLLayoutDirection RDLLayoutDirectionFromString(NSString *s) {
  return (RDLLayoutDirection)RDLEnumFromString(s, kRDLLayoutDirectionNames, kRDLLayoutDirectionNamesCount);
}
NSString *RDLStringFromLayoutDirection(RDLLayoutDirection v) {
  return RDLStringFromEnum(v, kRDLLayoutDirectionNames, kRDLLayoutDirectionNamesCount);
}

static const char *const kRDLGradientTypeNames[] = {
    "",           "None",          "LeftRight",        "TopBottom",     "Center",
    "DiagonalLeft", "DiagonalRight", "HorizontalCenter", "VerticalCenter"};
static const NSInteger kRDLGradientTypeNamesCount =
    (NSInteger)(sizeof(kRDLGradientTypeNames) / sizeof(*kRDLGradientTypeNames));
RDLGradientType RDLGradientTypeFromString(NSString *s) {
  return (RDLGradientType)RDLEnumFromString(s, kRDLGradientTypeNames, kRDLGradientTypeNamesCount);
}
NSString *RDLStringFromGradientType(RDLGradientType v) {
  return RDLStringFromEnum(v, kRDLGradientTypeNames, kRDLGradientTypeNamesCount);
}

static const char *const kRDLMarkupTypeNames[] = {"", "None", "HTML"};
static const NSInteger kRDLMarkupTypeNamesCount =
    (NSInteger)(sizeof(kRDLMarkupTypeNames) / sizeof(*kRDLMarkupTypeNames));
RDLMarkupType RDLMarkupTypeFromString(NSString *s) {
  return (RDLMarkupType)RDLEnumFromString(s, kRDLMarkupTypeNames, kRDLMarkupTypeNamesCount);
}
NSString *RDLStringFromMarkupType(RDLMarkupType v) {
  return RDLStringFromEnum(v, kRDLMarkupTypeNames, kRDLMarkupTypeNamesCount);
}

static const char *const kRDLListStyleNames[] = {"", "None", "Numbered", "Bulleted"};
static const NSInteger kRDLListStyleNamesCount =
    (NSInteger)(sizeof(kRDLListStyleNames) / sizeof(*kRDLListStyleNames));
RDLListStyle RDLListStyleFromString(NSString *s) {
  return (RDLListStyle)RDLEnumFromString(s, kRDLListStyleNames, kRDLListStyleNamesCount);
}
NSString *RDLStringFromListStyle(RDLListStyle v) {
  return RDLStringFromEnum(v, kRDLListStyleNames, kRDLListStyleNamesCount);
}

static const char *const kRDLTextEffectNames[] = {"", "None", "Shadow", "Emboss", "Embed", "Frame"};
static const NSInteger kRDLTextEffectNamesCount =
    (NSInteger)(sizeof(kRDLTextEffectNames) / sizeof(*kRDLTextEffectNames));
RDLTextEffect RDLTextEffectFromString(NSString *s) {
  return (RDLTextEffect)RDLEnumFromString(s, kRDLTextEffectNames, kRDLTextEffectNamesCount);
}
NSString *RDLStringFromTextEffect(RDLTextEffect v) {
  return RDLStringFromEnum(v, kRDLTextEffectNames, kRDLTextEffectNamesCount);
}

static const char *const kRDLUnicodeBiDiNames[] = {"", "Normal", "Embed", "BiDiOverride"};
static const NSInteger kRDLUnicodeBiDiNamesCount =
    (NSInteger)(sizeof(kRDLUnicodeBiDiNames) / sizeof(*kRDLUnicodeBiDiNames));
RDLUnicodeBiDi RDLUnicodeBiDiFromString(NSString *s) {
  return (RDLUnicodeBiDi)RDLEnumFromString(s, kRDLUnicodeBiDiNames, kRDLUnicodeBiDiNamesCount);
}
NSString *RDLStringFromUnicodeBiDi(RDLUnicodeBiDi v) {
  return RDLStringFromEnum(v, kRDLUnicodeBiDiNames, kRDLUnicodeBiDiNamesCount);
}

static const char *const kRDLBackgroundRepeatNames[] = {"",       "Repeat", "RepeatX", "RepeatY",
                                                        "NoRepeat", "Fit",    "Clip"};
static const NSInteger kRDLBackgroundRepeatNamesCount =
    (NSInteger)(sizeof(kRDLBackgroundRepeatNames) / sizeof(*kRDLBackgroundRepeatNames));
RDLBackgroundRepeat RDLBackgroundRepeatFromString(NSString *s) {
  return (RDLBackgroundRepeat)RDLEnumFromString(s, kRDLBackgroundRepeatNames,
                                                kRDLBackgroundRepeatNamesCount);
}
NSString *RDLStringFromBackgroundRepeat(RDLBackgroundRepeat v) {
  return RDLStringFromEnum(v, kRDLBackgroundRepeatNames, kRDLBackgroundRepeatNamesCount);
}

static const char *const kRDLBackgroundPositionNames[] = {
    "",     "Default", "Top",         "TopLeft", "TopRight",  "Left",
    "Center", "Right", "BottomRight", "Bottom",  "BottomLeft"};
static const NSInteger kRDLBackgroundPositionNamesCount =
    (NSInteger)(sizeof(kRDLBackgroundPositionNames) / sizeof(*kRDLBackgroundPositionNames));
RDLBackgroundPosition RDLBackgroundPositionFromString(NSString *s) {
  return (RDLBackgroundPosition)RDLEnumFromString(s, kRDLBackgroundPositionNames,
                                                  kRDLBackgroundPositionNamesCount);
}
NSString *RDLStringFromBackgroundPosition(RDLBackgroundPosition v) {
  return RDLStringFromEnum(v, kRDLBackgroundPositionNames, kRDLBackgroundPositionNamesCount);
}

static const char *const kRDLWritingModeNames[] = {"", "Horizontal", "Vertical", "Rotate270"};
static const NSInteger kRDLWritingModeNamesCount =
    (NSInteger)(sizeof(kRDLWritingModeNames) / sizeof(*kRDLWritingModeNames));
RDLWritingMode RDLWritingModeFromString(NSString *s) {
  return (RDLWritingMode)RDLEnumFromString(s, kRDLWritingModeNames, kRDLWritingModeNamesCount);
}
NSString *RDLStringFromWritingMode(RDLWritingMode v) {
  return RDLStringFromEnum(v, kRDLWritingModeNames, kRDLWritingModeNamesCount);
}

static const char *const kRDLCalendarNames[] = {
    "", "Default", "Gregorian", "GregorianArabic", "GregorianMiddleEastFrench", "GregorianTransliteratedEnglish",
    "GregorianTransliteratedFrench", "GregorianUSEnglish", "Hebrew", "Hijri", "Japanese", "Korean", "Taiwan",
    "ThaiBuddhist"};
static const NSInteger kRDLCalendarNamesCount = (NSInteger)(sizeof(kRDLCalendarNames) / sizeof(*kRDLCalendarNames));
RDLCalendar RDLCalendarFromString(NSString *s) {
  return (RDLCalendar)RDLEnumFromString(s, kRDLCalendarNames, kRDLCalendarNamesCount);
}
NSString *RDLStringFromCalendar(RDLCalendar v) {
  return RDLStringFromEnum(v, kRDLCalendarNames, kRDLCalendarNamesCount);
}

RDLKeepWithGroup RDLKeepWithGroupFromString(NSString *s) {
  return (RDLKeepWithGroup)RDLEnumFromString(s, kRDLKeepWithGroupNames, kRDLKeepWithGroupNamesCount);
}
NSString *RDLStringFromKeepWithGroup(RDLKeepWithGroup v) {
  return RDLStringFromEnum(v, kRDLKeepWithGroupNames, kRDLKeepWithGroupNamesCount);
}

static const char *const kRDLFilterOperatorNames[] = {"", "Equal", "NotEqual", "GreaterThan", "GreaterThanOrEqual", "LessThan", "LessThanOrEqual", "Like", "TopN", "BottomN", "TopPercent", "BottomPercent", "In", "Between", "Contains"};
static const NSInteger kRDLFilterOperatorNamesCount = (NSInteger)(sizeof(kRDLFilterOperatorNames) / sizeof(*kRDLFilterOperatorNames));
RDLFilterOperator RDLFilterOperatorFromString(NSString *s) {
  return (RDLFilterOperator)RDLEnumFromString(s, kRDLFilterOperatorNames, kRDLFilterOperatorNamesCount);
}
NSString *RDLStringFromFilterOperator(RDLFilterOperator v) {
  return RDLStringFromEnum(v, kRDLFilterOperatorNames, kRDLFilterOperatorNamesCount);
}

static const char *const kRDLSortDirectionNames[] = {"", "Ascending", "Descending"};
static const NSInteger kRDLSortDirectionNamesCount = (NSInteger)(sizeof(kRDLSortDirectionNames) / sizeof(*kRDLSortDirectionNames));
RDLSortDirection RDLSortDirectionFromString(NSString *s) {
  return (RDLSortDirection)RDLEnumFromString(s, kRDLSortDirectionNames, kRDLSortDirectionNamesCount);
}
NSString *RDLStringFromSortDirection(RDLSortDirection v) {
  return RDLStringFromEnum(v, kRDLSortDirectionNames, kRDLSortDirectionNamesCount);
}

static const char *const kRDLParameterDataTypeNames[] = {"", "Boolean", "DateTime", "Integer", "Float", "String"};
static const NSInteger kRDLParameterDataTypeNamesCount = (NSInteger)(sizeof(kRDLParameterDataTypeNames) / sizeof(*kRDLParameterDataTypeNames));
RDLParameterDataType RDLParameterDataTypeFromString(NSString *s) {
  return (RDLParameterDataType)RDLEnumFromString(s, kRDLParameterDataTypeNames, kRDLParameterDataTypeNamesCount);
}
NSString *RDLStringFromParameterDataType(RDLParameterDataType v) {
  return RDLStringFromEnum(v, kRDLParameterDataTypeNames, kRDLParameterDataTypeNamesCount);
}

static const char *const kRDLUsedInQueryNames[] = {"", "False", "True", "Auto"};
static const NSInteger kRDLUsedInQueryNamesCount = (NSInteger)(sizeof(kRDLUsedInQueryNames) / sizeof(*kRDLUsedInQueryNames));
RDLUsedInQuery RDLUsedInQueryFromString(NSString *s) {
  return (RDLUsedInQuery)RDLEnumFromString(s, kRDLUsedInQueryNames, kRDLUsedInQueryNamesCount);
}
NSString *RDLStringFromUsedInQuery(RDLUsedInQuery v) {
  return RDLStringFromEnum(v, kRDLUsedInQueryNames, kRDLUsedInQueryNamesCount);
}

static const char *const kRDLAutoBooleanNames[] = {"", "Auto", "True", "False"};
static const NSInteger kRDLAutoBooleanNamesCount = (NSInteger)(sizeof(kRDLAutoBooleanNames) / sizeof(*kRDLAutoBooleanNames));
RDLAutoBoolean RDLAutoBooleanFromString(NSString *s) {
  return (RDLAutoBoolean)RDLEnumFromString(s, kRDLAutoBooleanNames, kRDLAutoBooleanNamesCount);
}
NSString *RDLStringFromAutoBoolean(RDLAutoBoolean v) {
  return RDLStringFromEnum(v, kRDLAutoBooleanNames, kRDLAutoBooleanNamesCount);
}

static const char *const kRDLCommandTypeNames[] = {"", "Text", "StoredProcedure", "TableDirect"};
static const NSInteger kRDLCommandTypeNamesCount = (NSInteger)(sizeof(kRDLCommandTypeNames) / sizeof(*kRDLCommandTypeNames));
RDLCommandType RDLCommandTypeFromString(NSString *s) {
  return (RDLCommandType)RDLEnumFromString(s, kRDLCommandTypeNames, kRDLCommandTypeNamesCount);
}
NSString *RDLStringFromCommandType(RDLCommandType v) {
  return RDLStringFromEnum(v, kRDLCommandTypeNames, kRDLCommandTypeNamesCount);
}

// RDL writes .NET type names, sometimes with the "System." prefix.
static const char *const kRDLFieldDataTypeNames[] = {"",       "Boolean", "DateTime", "Short",  "Integer",
                                                     "Long",   "Single",  "Float",    "Decimal", "String"};
static const NSInteger kRDLFieldDataTypeNamesCount =
    (NSInteger)(sizeof(kRDLFieldDataTypeNames) / sizeof(*kRDLFieldDataTypeNames));
RDLFieldDataType RDLFieldDataTypeFromString(NSString *s) {
  NSString *bare = [s hasPrefix:@"System."] ? [s substringFromIndex:7] : s;
  // The names RDL uses are not all the names .NET uses. A whole-number type
  // goes in the signed one that holds its range.
  NSDictionary<NSString *, NSString *> *dotNet = @{
    @"byte" : @"Short", @"sbyte" : @"Short", @"int16" : @"Short", @"uint16" : @"Integer", @"int32" : @"Integer",
    @"uint32" : @"Long", @"int64" : @"Long", @"uint64" : @"Decimal", @"double" : @"Float"
  };
  bare = dotNet[[bare lowercaseString]] ?: bare;
  return (RDLFieldDataType)RDLEnumFromString(bare, kRDLFieldDataTypeNames,
                                              kRDLFieldDataTypeNamesCount);
}
NSString *RDLStringFromFieldDataType(RDLFieldDataType v) {
  return RDLStringFromEnum(v, kRDLFieldDataTypeNames, kRDLFieldDataTypeNamesCount);
}

static const char *const kRDLChartTypeNames[] = {"",     "Column",   "Bar",     "Line",  "Area",
                                                 "Pie",  "Doughnut", "Scatter", "Bubble",
                                                 "Range", "RangeColumn", "RangeBar", "Stock", "Candlestick",
                                                 "Funnel", "Pyramid", "Polar", "Radar"};
static const NSInteger kRDLChartTypeNamesCount = (NSInteger)(sizeof(kRDLChartTypeNames) / sizeof(*kRDLChartTypeNames));
BOOL RDLChartTypeIsRange(RDLChartType type) {
  return type == RDLChartTypeRange || type == RDLChartTypeRangeColumn || type == RDLChartTypeRangeBar ||
         type == RDLChartTypeStock || type == RDLChartTypeCandlestick;
}

RDLChartType RDLChartTypeFromString(NSString *s) {
  return (RDLChartType)RDLEnumFromString(s, kRDLChartTypeNames, kRDLChartTypeNamesCount);
}
NSString *RDLStringFromChartType(RDLChartType v) {
  return RDLStringFromEnum(v, kRDLChartTypeNames, kRDLChartTypeNamesCount);
}

static const char *const kRDLChartSubtypeNames[] = {"",       "Plain",  "Stacked",
                                                    "PercentStacked", "Smooth", "Exploded", "Stepped"};
static const NSInteger kRDLChartSubtypeNamesCount =
    (NSInteger)(sizeof(kRDLChartSubtypeNames) / sizeof(*kRDLChartSubtypeNames));
RDLChartSubtype RDLChartSubtypeFromString(NSString *s) {
  return (RDLChartSubtype)RDLEnumFromString(s, kRDLChartSubtypeNames, kRDLChartSubtypeNamesCount);
}
NSString *RDLStringFromChartSubtype(RDLChartSubtype v) {
  return RDLStringFromEnum(v, kRDLChartSubtypeNames, kRDLChartSubtypeNamesCount);
}

static const char *const kRDLChartLegendPositionNames[] = {
    "",         "TopLeft",    "TopCenter",   "TopRight",    "LeftTop",     "LeftCenter",
    "LeftBottom", "RightTop", "RightCenter", "RightBottom", "BottomLeft",  "BottomCenter",
    "BottomRight"};
static const NSInteger kRDLChartLegendPositionNamesCount =
    (NSInteger)(sizeof(kRDLChartLegendPositionNames) / sizeof(*kRDLChartLegendPositionNames));
RDLChartLegendPosition RDLChartLegendPositionFromString(NSString *s) {
  return (RDLChartLegendPosition)RDLEnumFromString(s, kRDLChartLegendPositionNames,
                                                    kRDLChartLegendPositionNamesCount);
}
NSString *RDLStringFromChartLegendPosition(RDLChartLegendPosition v) {
  return RDLStringFromEnum(v, kRDLChartLegendPositionNames, kRDLChartLegendPositionNamesCount);
}

static const char *const kRDLChartPaletteNames[] = {
    "",       "Default", "EarthTones",   "Excel", "GrayScale", "Pastel",       "Light",
    "SemiTransparent",   "Custom",       "Berry", "BrightPastel", "Chocolate", "Fire",
    "Pacific", "PacificLight", "PacificSemiTransparent", "SeaGreen"};
static const NSInteger kRDLChartPaletteNamesCount =
    (NSInteger)(sizeof(kRDLChartPaletteNames) / sizeof(*kRDLChartPaletteNames));
RDLChartPalette RDLChartPaletteFromString(NSString *s) {
  return (RDLChartPalette)RDLEnumFromString(s, kRDLChartPaletteNames, kRDLChartPaletteNamesCount);
}
NSString *RDLStringFromChartPalette(RDLChartPalette v) {
  return RDLStringFromEnum(v, kRDLChartPaletteNames, kRDLChartPaletteNamesCount);
}

static const char *const kRDLChartAxisMarginNames[] = {"", "Auto", "True", "False"};
static const NSInteger kRDLChartAxisMarginNamesCount =
    (NSInteger)(sizeof(kRDLChartAxisMarginNames) / sizeof(*kRDLChartAxisMarginNames));
RDLChartAxisMargin RDLChartAxisMarginFromString(NSString *s) {
  return (RDLChartAxisMargin)RDLEnumFromString(s, kRDLChartAxisMarginNames, kRDLChartAxisMarginNamesCount);
}
NSString *RDLStringFromChartAxisMargin(RDLChartAxisMargin v) {
  return RDLStringFromEnum(v, kRDLChartAxisMarginNames, kRDLChartAxisMarginNamesCount);
}

static const char *const kRDLChartTickMarksNames[] = {"", "None", "Inside", "Outside", "Cross"};
static const NSInteger kRDLChartTickMarksNamesCount =
    (NSInteger)(sizeof(kRDLChartTickMarksNames) / sizeof(*kRDLChartTickMarksNames));
RDLChartTickMarks RDLChartTickMarksFromString(NSString *s) {
  return (RDLChartTickMarks)RDLEnumFromString(s, kRDLChartTickMarksNames, kRDLChartTickMarksNamesCount);
}
NSString *RDLStringFromChartTickMarks(RDLChartTickMarks v) {
  return RDLStringFromEnum(v, kRDLChartTickMarksNames, kRDLChartTickMarksNamesCount);
}

static const char *const kRDLChartDataLabelPositionNames[] = {
    "",     "Auto",        "Top",    "TopLeft",    "TopRight", "Left",
    "Center", "Right",     "BottomRight", "Bottom", "BottomLeft", "Outside"};
static const NSInteger kRDLChartDataLabelPositionNamesCount =
    (NSInteger)(sizeof(kRDLChartDataLabelPositionNames) / sizeof(*kRDLChartDataLabelPositionNames));
RDLChartDataLabelPosition RDLChartDataLabelPositionFromString(NSString *s) {
  return (RDLChartDataLabelPosition)RDLEnumFromString(s, kRDLChartDataLabelPositionNames,
                                                      kRDLChartDataLabelPositionNamesCount);
}
NSString *RDLStringFromChartDataLabelPosition(RDLChartDataLabelPosition v) {
  return RDLStringFromEnum(v, kRDLChartDataLabelPositionNames, kRDLChartDataLabelPositionNamesCount);
}

@implementation RDLChartDataLabel
@end

static const char *const kRDLChartMarkerTypeNames[] = {
    "",       "None",  "Square", "Circle", "Diamond", "Triangle",
    "Cross",  "Star4", "Star5",  "Star6",  "Star10",  "Auto"};
static const NSInteger kRDLChartMarkerTypeNamesCount =
    (NSInteger)(sizeof(kRDLChartMarkerTypeNames) / sizeof(*kRDLChartMarkerTypeNames));
RDLChartMarkerType RDLChartMarkerTypeFromString(NSString *s) {
  return (RDLChartMarkerType)RDLEnumFromString(s, kRDLChartMarkerTypeNames, kRDLChartMarkerTypeNamesCount);
}
NSString *RDLStringFromChartMarkerType(RDLChartMarkerType v) {
  return RDLStringFromEnum(v, kRDLChartMarkerTypeNames, kRDLChartMarkerTypeNamesCount);
}

@implementation RDLChartMarker
@end

static const char *const kRDLChartAxisLocationNames[] = {"", "Default", "Opposite"};
static const NSInteger kRDLChartAxisLocationNamesCount =
    (NSInteger)(sizeof(kRDLChartAxisLocationNames) / sizeof(*kRDLChartAxisLocationNames));
RDLChartAxisLocation RDLChartAxisLocationFromString(NSString *s) {
  return (RDLChartAxisLocation)RDLEnumFromString(s, kRDLChartAxisLocationNames, kRDLChartAxisLocationNamesCount);
}
NSString *RDLStringFromChartAxisLocation(RDLChartAxisLocation v) {
  return RDLStringFromEnum(v, kRDLChartAxisLocationNames, kRDLChartAxisLocationNamesCount);
}

static const char *const kRDLChartLegendLayoutNames[] = {"", "AutoTable", "Column", "Row", "WideTable", "TallTable"};
static const NSInteger kRDLChartLegendLayoutNamesCount =
    (NSInteger)(sizeof(kRDLChartLegendLayoutNames) / sizeof(*kRDLChartLegendLayoutNames));
RDLChartLegendLayout RDLChartLegendLayoutFromString(NSString *s) {
  return (RDLChartLegendLayout)RDLEnumFromString(s, kRDLChartLegendLayoutNames, kRDLChartLegendLayoutNamesCount);
}
NSString *RDLStringFromChartLegendLayout(RDLChartLegendLayout v) {
  return RDLStringFromEnum(v, kRDLChartLegendLayoutNames, kRDLChartLegendLayoutNamesCount);
}

static const char *const kRDLChartTitlePositionNames[] = {
    "",         "TopCenter",   "TopLeft",     "TopRight",    "LeftTop",      "LeftCenter", "LeftBottom",
    "RightTop", "RightCenter", "RightBottom", "BottomRight", "BottomCenter", "BottomLeft"};
static const NSInteger kRDLChartTitlePositionNamesCount =
    (NSInteger)(sizeof(kRDLChartTitlePositionNames) / sizeof(*kRDLChartTitlePositionNames));
RDLChartTitlePosition RDLChartTitlePositionFromString(NSString *s) {
  return (RDLChartTitlePosition)RDLEnumFromString(s, kRDLChartTitlePositionNames, kRDLChartTitlePositionNamesCount);
}
NSString *RDLStringFromChartTitlePosition(RDLChartTitlePosition v) {
  return RDLStringFromEnum(v, kRDLChartTitlePositionNames, kRDLChartTitlePositionNamesCount);
}

static const char *const kRDLChartAxisTitlePositionNames[] = {"", "Center", "Near", "Far"};
static const NSInteger kRDLChartAxisTitlePositionNamesCount =
    (NSInteger)(sizeof(kRDLChartAxisTitlePositionNames) / sizeof(*kRDLChartAxisTitlePositionNames));
RDLChartAxisTitlePosition RDLChartAxisTitlePositionFromString(NSString *s) {
  return (RDLChartAxisTitlePosition)RDLEnumFromString(s, kRDLChartAxisTitlePositionNames,
                                                      kRDLChartAxisTitlePositionNamesCount);
}
NSString *RDLStringFromChartAxisTitlePosition(RDLChartAxisTitlePosition v) {
  return RDLStringFromEnum(v, kRDLChartAxisTitlePositionNames, kRDLChartAxisTitlePositionNamesCount);
}

@implementation RDLLaidOutChartAxis
@end

@implementation RDLChartTextStyle
- (instancetype)init {
  if ((self = [super init]))
    _scale = 1;
  return self;
}
@end

// Series colours. The named palettes are Microsoft's own -- the colours the
// .NET chart control SSRS draws with gives them, in its order -- so a chart
// asking for one looks as it does there. Default and the Pacific palettes are
// not published; they keep this kit's own muted colours, Pacific sharing
// Default's, and PacificLight and PacificSemiTransparent this kit's light and
// see-through ones. Custom has none of its own: they are the chart's.
NSArray<NSString *> *RDLColorsForChartPalette(RDLChartPalette palette) {
  switch (palette) {
  case RDLChartPalettePastel:
    return @[ @"#87ceeb", @"#32cd32", @"#ba55d3", @"#f08080", @"#4682b4", @"#9acd32", @"#40e0d0",
             @"#ff69b4", @"#f0e68c", @"#d2b48c", @"#8fbc8b", @"#6495ed", @"#dda0dd", @"#5f9ea0",
             @"#ffdab9", @"#ffa07a" ];
  case RDLChartPaletteEarthTones:
    return @[ @"#ff8000", @"#b8860b", @"#c04000", @"#6b8e23", @"#cd853f", @"#c0c000", @"#228b22",
             @"#d2691e", @"#808000", @"#20b2aa", @"#f4a460", @"#00c000", @"#8fbc8b", @"#b22222",
             @"#8b4513", @"#c00000" ];
  case RDLChartPaletteSemiTransparent:
    return @[ @"#96ff0000", @"#9600ff00", @"#960000ff", @"#96ffff00", @"#9600ffff", @"#96ff00ff",
             @"#96aa7814", @"#50ff0000", @"#5000ff00", @"#500000ff", @"#50ffff00", @"#5000ffff",
             @"#50ff00ff", @"#50aa7814", @"#96647832", @"#96285a96" ];
  case RDLChartPaletteLight:
    return @[ @"#e6e6fa", @"#fff0f5", @"#ffdab9", @"#fffacd", @"#ffe4e1", @"#f0fff0", @"#f0f8ff",
             @"#f5f5f5", @"#faebd7", @"#e0ffff" ];
  case RDLChartPaletteExcel:
    return @[ @"#9999ff", @"#993366", @"#ffffcc", @"#ccffff", @"#660066", @"#ff8080", @"#0066cc",
             @"#ccccff", @"#000080", @"#ff00ff", @"#ffff00", @"#00ffff", @"#800080", @"#800000",
             @"#008080", @"#0000ff" ];
  case RDLChartPaletteBerry:
    return @[ @"#8a2be2", @"#ba55d3", @"#4169e1", @"#c71585", @"#0000ff", @"#8a2be2", @"#da70d6",
             @"#7b68ee", @"#c000c0", @"#0000cd", @"#800080" ];
  case RDLChartPaletteChocolate:
    return @[ @"#a0522d", @"#d2691e", @"#8b0000", @"#cd853f", @"#a52a2a", @"#f4a460", @"#8b4513",
             @"#c04000", @"#b22222", @"#b65c3a" ];
  case RDLChartPaletteFire:
    return @[ @"#ffd700", @"#ff0000", @"#ff1493", @"#dc143c", @"#ff8c00", @"#ff00ff", @"#ffff00",
             @"#ff4500", @"#c71585", @"#dde221" ];
  case RDLChartPaletteSeaGreen:
    return @[ @"#2e8b57", @"#66cdaa", @"#4682b4", @"#008b8b", @"#5f9ea0", @"#3cb371", @"#48d1cc",
             @"#b0c4de", @"#8fbc8b", @"#87ceeb" ];
  case RDLChartPaletteBrightPastel:
    return @[ @"#418cf0", @"#fcb441", @"#e0400a", @"#056492", @"#bfbfbf", @"#1a3b69", @"#ffe382",
             @"#129cdd", @"#ca6b4b", @"#005cdb", @"#f3d288", @"#506381", @"#f1b9a8", @"#e0830a",
             @"#7893be" ];
  case RDLChartPaletteGrayScale:
    return @[ @"#c8c8c8", @"#bdbdbd", @"#b2b2b2", @"#a7a7a7", @"#9c9c9c", @"#919191", @"#868686",
             @"#7b7b7b", @"#707070", @"#656565", @"#5a5a5a", @"#4f4f4f", @"#444444", @"#393939",
             @"#2e2e2e", @"#232323" ];
  case RDLChartPalettePacificLight:
    return @[ @"#cfe0ec", @"#f0d5cf", @"#dbe8c8", @"#e4dcec", @"#cfe6e2", @"#f2e3c8", @"#ded7c9" ];
  case RDLChartPalettePacificSemiTransparent:
    return @[ @"#6f8fae", @"#ae7f78", @"#93a878", @"#9a8caa", @"#78a49e", @"#c0a173", @"#9c9384" ];
  case RDLChartPaletteCustom:
    return @[];
  case RDLChartPaletteDefault:
  case RDLChartPalettePacific:
  case RDLChartPaletteUnspecified:
  default:
    return @[ @"#4a6b8a", @"#a8603f", @"#6b7f4a", @"#7a5f8a", @"#3f7f78", @"#b08a4a", @"#5c574e" ];
  }
}


BOOL RDLFontWeightIsBold(RDLFontWeight weight) {
  switch (weight) {
    case RDLFontWeightBold:
    case RDLFontWeightBolder:
    case RDLFontWeight600:
    case RDLFontWeight700:
    case RDLFontWeight800:
    case RDLFontWeight900:
    case RDLFontWeightSemiBold:
    case RDLFontWeightHeavy:
    case RDLFontWeightExtraBold:
      return YES;
    default:
      return NO;
  }
}

BOOL RDLFilterOperatorTakesMultipleValues(RDLFilterOperator op) {
  return op == RDLFilterOperatorIn || op == RDLFilterOperatorBetween;
}

RDLReportUnit RDLReportUnitFromString(NSString *name) {
  NSString *n = [name lowercaseString];
  if ([n isEqualToString:@"cm"] || [n isEqualToString:@"centimeter"] ||
      [n isEqualToString:@"centimetre"] || [n isEqualToString:@"mm"])
    return RDLReportUnitCentimeter;
  if ([n isEqualToString:@"inch"] || [n isEqualToString:@"in"])
    return RDLReportUnitInch;
  return RDLReportUnitUnspecified;
}

NSString *RDLStringFromReportUnit(RDLReportUnit unit) {
  return unit == RDLReportUnitCentimeter ? @"Cm" : @"Inch";
}

NSString *RDLAbbreviationForReportUnit(RDLReportUnit unit) {
  return unit == RDLReportUnitCentimeter ? @"cm" : @"in";
}

double RDLUnitsFromInches(double inches, RDLReportUnit unit) {
  return unit == RDLReportUnitCentimeter ? inches * RDLCentimetersPerInch : inches;
}

double RDLInchesFromUnits(double value, RDLReportUnit unit) {
  return unit == RDLReportUnitCentimeter ? value / RDLCentimetersPerInch : value;
}
