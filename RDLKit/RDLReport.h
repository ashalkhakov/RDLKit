#import "RDLCompatibility.h"
#import "RDLExpression.h"
#import "RDLBarcodePattern.h"

/* Exported when built for Windows (its GNUmakefile), imported elsewhere. */
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif
@class RDLCodeModule;

// RDL 2010/01 object model (MS-RDL subset); layout expands Tablix, so backends never see one.

// Every enum's zero case is Unspecified: unset differs from the RDL default (sparse run styles inherit; the writer omits it).

typedef NS_ENUM(NSInteger, RDLBorderStyle) {
  RDLBorderStyleUnspecified = 0,
  RDLBorderStyleDefault,
  RDLBorderStyleNone,
  RDLBorderStyleDotted,
  RDLBorderStyleDashed,
  RDLBorderStyleSolid,
  RDLBorderStyleDouble,
  RDLBorderStyleGroove,
  RDLBorderStyleRidge,
  RDLBorderStyleInset,
  RDLBorderStyleWindowInset,
  RDLBorderStyleOutset,
};

typedef NS_ENUM(NSInteger, RDLFontWeight) {
  RDLFontWeightUnspecified = 0,
  RDLFontWeightLighter,
  RDLFontWeightNormal,
  RDLFontWeightBold,
  RDLFontWeightBolder,
  RDLFontWeight100, RDLFontWeight200, RDLFontWeight300,
  RDLFontWeight400, RDLFontWeight500, RDLFontWeight600,
  RDLFontWeight700, RDLFontWeight800, RDLFontWeight900,
  // Not MS-RDL, but the renderers have always drawn these bold.
  RDLFontWeightSemiBold, RDLFontWeightHeavy, RDLFontWeightExtraBold,
};
// Bold, Bolder and 600 and up.
RDLKIT_EXPORT BOOL RDLFontWeightIsBold(RDLFontWeight weight);

typedef NS_ENUM(NSInteger, RDLFontStyle) {
  RDLFontStyleUnspecified = 0,
  RDLFontStyleNormal,
  RDLFontStyleItalic,
};

typedef NS_ENUM(NSInteger, RDLTextAlign) {
  RDLTextAlignUnspecified = 0,
  RDLTextAlignGeneral,
  RDLTextAlignLeft,
  RDLTextAlignCenter,
  RDLTextAlignRight,
  RDLTextAlignJustify,
};

typedef NS_ENUM(NSInteger, RDLVerticalAlign) {
  RDLVerticalAlignUnspecified = 0,
  RDLVerticalAlignTop,
  RDLVerticalAlignMiddle,
  RDLVerticalAlignBottom,
};

typedef NS_ENUM(NSInteger, RDLTextDecoration) {
  RDLTextDecorationUnspecified = 0,
  RDLTextDecorationNone,
  RDLTextDecorationUnderline,
  RDLTextDecorationOverline,
  RDLTextDecorationLineThrough,
};

typedef NS_ENUM(NSInteger, RDLImageSource) {
  RDLImageSourceUnspecified = 0,
  RDLImageSourceExternal,
  RDLImageSourceEmbedded,
  RDLImageSourceDatabase,
};

typedef NS_ENUM(NSInteger, RDLImageSizing) {
  RDLImageSizingUnspecified = 0,
  RDLImageSizingAutoSize,
  RDLImageSizingFit,
  RDLImageSizingFitProportional,
  RDLImageSizingClip,
};

typedef NS_ENUM(NSInteger, RDLPageBreakLocation) {
  RDLPageBreakLocationUnspecified = 0,
  RDLPageBreakLocationNone,
  RDLPageBreakLocationStart,
  RDLPageBreakLocationEnd,
  RDLPageBreakLocationStartAndEnd,
  RDLPageBreakLocationBetween,
};

// RTL mirrors the region: row headers on the right, first column rightmost.
typedef NS_ENUM(NSInteger, RDLLayoutDirection) {
  RDLLayoutDirectionUnspecified = 0,
  RDLLayoutDirectionLTR,
  RDLLayoutDirectionRTL,
};

typedef NS_ENUM(NSInteger, RDLListStyle) {
  RDLListStyleUnspecified = 0,
  RDLListStyleNone,
  RDLListStyleNumbered,
  RDLListStyleBulleted,
};

typedef NS_ENUM(NSInteger, RDLMarkupType) {
  RDLMarkupTypeUnspecified = 0,
  RDLMarkupTypeNone,
  RDLMarkupTypeHTML,
};

typedef NS_ENUM(NSInteger, RDLTextEffect) {
  RDLTextEffectUnspecified = 0,
  RDLTextEffectNone,
  RDLTextEffectShadow,
  RDLTextEffectEmboss,
  RDLTextEffectEmbed,
  RDLTextEffectFrame,
};

typedef NS_ENUM(NSInteger, RDLUnicodeBiDi) {
  RDLUnicodeBiDiUnspecified = 0,
  RDLUnicodeBiDiNormal,
  RDLUnicodeBiDiEmbed,
  RDLUnicodeBiDiBiDiOverride,
};

typedef NS_ENUM(NSInteger, RDLBackgroundRepeat) {
  RDLBackgroundRepeatUnspecified = 0,
  RDLBackgroundRepeatRepeat,
  RDLBackgroundRepeatRepeatX,
  RDLBackgroundRepeatRepeatY,
  RDLBackgroundRepeatNoRepeat,
  RDLBackgroundRepeatFit,
  RDLBackgroundRepeatClip,
};

// Where a background image that is not tiled over the whole box sits.
typedef NS_ENUM(NSInteger, RDLBackgroundPosition) {
  RDLBackgroundPositionUnspecified = 0,
  RDLBackgroundPositionDefault,
  RDLBackgroundPositionTop,
  RDLBackgroundPositionTopLeft,
  RDLBackgroundPositionTopRight,
  RDLBackgroundPositionLeft,
  RDLBackgroundPositionCenter,
  RDLBackgroundPositionRight,
  RDLBackgroundPositionBottomRight,
  RDLBackgroundPositionBottom,
  RDLBackgroundPositionBottomLeft,
};

// The Center kinds put the end colour in the middle of the box or of a centre line.
typedef NS_ENUM(NSInteger, RDLGradientType) {
  RDLGradientTypeUnspecified = 0,
  RDLGradientTypeNone,
  RDLGradientTypeLeftRight,
  RDLGradientTypeTopBottom,
  RDLGradientTypeCenter,
  RDLGradientTypeDiagonalLeft,
  RDLGradientTypeDiagonalRight,
  RDLGradientTypeHorizontalCenter,
  RDLGradientTypeVerticalCenter,
};

// Vertical reads top to bottom, turned right; Rotate270 bottom to top, turned left.
typedef NS_ENUM(NSInteger, RDLWritingMode) {
  RDLWritingModeUnspecified = 0,
  RDLWritingModeHorizontal,
  RDLWritingModeVertical,
  RDLWritingModeRotate270,
};

typedef NS_ENUM(NSInteger, RDLKeepWithGroup) {
  RDLKeepWithGroupUnspecified = 0,
  RDLKeepWithGroupNone,
  RDLKeepWithGroupBefore,
  RDLKeepWithGroupAfter,
};

typedef NS_ENUM(NSInteger, RDLFilterOperator) {
  RDLFilterOperatorUnspecified = 0,
  RDLFilterOperatorEqual,
  RDLFilterOperatorNotEqual,
  RDLFilterOperatorGreaterThan,
  RDLFilterOperatorGreaterThanOrEqual,
  RDLFilterOperatorLessThan,
  RDLFilterOperatorLessThanOrEqual,
  RDLFilterOperatorLike,
  RDLFilterOperatorTopN,
  RDLFilterOperatorBottomN,
  RDLFilterOperatorTopPercent,
  RDLFilterOperatorBottomPercent,
  RDLFilterOperatorIn,
  RDLFilterOperatorBetween,
  // Not MS-RDL, but the layout engine has always honoured it.
  RDLFilterOperatorContains,
};
// In and Between read every value; the rest compare against the first.
RDLKIT_EXPORT BOOL RDLFilterOperatorTakesMultipleValues(RDLFilterOperator op);

typedef NS_ENUM(NSInteger, RDLSortDirection) {
  RDLSortDirectionUnspecified = 0,
  RDLSortDirectionAscending,
  RDLSortDirectionDescending,
};

typedef NS_ENUM(NSInteger, RDLParameterDataType) {
  RDLParameterDataTypeUnspecified = 0,
  RDLParameterDataTypeBoolean,
  RDLParameterDataTypeDateTime,
  RDLParameterDataTypeInteger,
  RDLParameterDataTypeFloat,
  RDLParameterDataTypeString,
};

// Auto, the default, works it out.
typedef NS_ENUM(NSInteger, RDLUsedInQuery) {
  RDLUsedInQueryUnspecified = 0,
  RDLUsedInQueryFalse,
  RDLUsedInQueryTrue,
  RDLUsedInQueryAuto,
};

// Auto is the data provider's say, which for a document is False.
typedef NS_ENUM(NSInteger, RDLAutoBoolean) {
  RDLAutoBooleanUnspecified = 0,
  RDLAutoBooleanAuto,
  RDLAutoBooleanTrue,
  RDLAutoBooleanFalse,
};

typedef NS_ENUM(NSInteger, RDLCommandType) {
  RDLCommandTypeUnspecified = 0,
  RDLCommandTypeText,
  RDLCommandTypeStoredProcedure,
  RDLCommandTypeTableDirect,
};

// RDL writes .NET type names, "System." optional; Unknown means undeclared, which is common and not an error.
typedef NS_ENUM(NSInteger, RDLFieldDataType) {
  RDLFieldDataTypeUnknown = 0,
  RDLFieldDataTypeBoolean,
  RDLFieldDataTypeDateTime,
  RDLFieldDataTypeShort,    // Int16, and Byte and SByte, which it holds
  RDLFieldDataTypeInteger,  // Int32, and UInt16
  RDLFieldDataTypeLong,     // Int64, and UInt32
  RDLFieldDataTypeSingle,
  RDLFieldDataTypeFloat,    // Double
  RDLFieldDataTypeDecimal,  // Decimal, and UInt64
  RDLFieldDataTypeString,
};

typedef NS_ENUM(NSInteger, RDLChartType) {
  RDLChartTypeUnspecified = 0,
  RDLChartTypeColumn,
  RDLChartTypeBar,
  RDLChartTypeLine,
  RDLChartTypeArea,
  RDLChartTypePie,
  RDLChartTypeDoughnut,
  RDLChartTypeScatter,
  RDLChartTypeBubble,
  // Also a stock chart's and a candlestick's high, low, open and close.
  RDLChartTypeRange,
  RDLChartTypeRangeColumn,
  RDLChartTypeRangeBar,
  RDLChartTypeStock,
  RDLChartTypeCandlestick,
  // A funnel stacks from the top, a pyramid from its base.
  RDLChartTypeFunnel,
  RDLChartTypePyramid,
  RDLChartTypePolar,
  RDLChartTypeRadar,
};
// Plots each point's High and Low rather than one value.
RDLKIT_EXPORT BOOL RDLChartTypeIsRange(RDLChartType type);

// PercentStacked scales each category to full height.
typedef NS_ENUM(NSInteger, RDLChartSubtype) {
  RDLChartSubtypeUnspecified = 0,
  RDLChartSubtypePlain,
  RDLChartSubtypeStacked,
  RDLChartSubtypePercentStacked,
  RDLChartSubtypeSmooth,   // Line
  RDLChartSubtypeExploded, // Pie / Doughnut
  RDLChartSubtypeStepped,  // Line
};

// The edge first, then where along it.
typedef NS_ENUM(NSInteger, RDLChartLegendPosition) {
  RDLChartLegendPositionUnspecified = 0,
  RDLChartLegendPositionTopLeft,
  RDLChartLegendPositionTopCenter,
  RDLChartLegendPositionTopRight,
  RDLChartLegendPositionLeftTop,
  RDLChartLegendPositionLeftCenter,
  RDLChartLegendPositionLeftBottom,
  RDLChartLegendPositionRightTop,
  RDLChartLegendPositionRightCenter,
  RDLChartLegendPositionRightBottom,
  RDLChartLegendPositionBottomLeft,
  RDLChartLegendPositionBottomCenter,
  RDLChartLegendPositionBottomRight,
};

typedef NS_ENUM(NSInteger, RDLChartPalette) {
  RDLChartPaletteUnspecified = 0,
  RDLChartPaletteDefault,
  RDLChartPaletteEarthTones,
  RDLChartPaletteExcel,
  RDLChartPaletteGrayScale,
  RDLChartPalettePastel,
  RDLChartPaletteLight,
  RDLChartPaletteSemiTransparent,
  RDLChartPaletteCustom,
  RDLChartPaletteBerry,
  RDLChartPaletteBrightPastel,
  RDLChartPaletteChocolate,
  RDLChartPaletteFire,
  RDLChartPalettePacific,
  RDLChartPalettePacificLight,
  RDLChartPalettePacificSemiTransparent,
  RDLChartPaletteSeaGreen,
};

typedef NS_ENUM(NSInteger, RDLChartTickMarks) {
  RDLChartTickMarksUnspecified = 0,
  RDLChartTickMarksNone,
  RDLChartTickMarksInside,
  RDLChartTickMarksOutside,
  RDLChartTickMarksCross,
};


RDLKIT_EXPORT RDLBorderStyle RDLBorderStyleFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromBorderStyle(RDLBorderStyle v);
RDLKIT_EXPORT RDLFontWeight RDLFontWeightFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromFontWeight(RDLFontWeight v);
RDLKIT_EXPORT RDLFontStyle RDLFontStyleFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromFontStyle(RDLFontStyle v);
RDLKIT_EXPORT RDLTextAlign RDLTextAlignFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromTextAlign(RDLTextAlign v);
RDLKIT_EXPORT RDLVerticalAlign RDLVerticalAlignFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromVerticalAlign(RDLVerticalAlign v);
RDLKIT_EXPORT RDLTextDecoration RDLTextDecorationFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromTextDecoration(RDLTextDecoration v);
RDLKIT_EXPORT RDLImageSource RDLImageSourceFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromImageSource(RDLImageSource v);
RDLKIT_EXPORT RDLImageSizing RDLImageSizingFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromImageSizing(RDLImageSizing v);
RDLKIT_EXPORT RDLPageBreakLocation RDLPageBreakLocationFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromPageBreakLocation(RDLPageBreakLocation v);
RDLKIT_EXPORT RDLLayoutDirection RDLLayoutDirectionFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromLayoutDirection(RDLLayoutDirection v);
RDLKIT_EXPORT RDLWritingMode RDLWritingModeFromString(NSString *s);
RDLKIT_EXPORT RDLCalendar RDLCalendarFromString(NSString *s);
RDLKIT_EXPORT RDLGradientType RDLGradientTypeFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromGradientType(RDLGradientType v);
RDLKIT_EXPORT RDLBackgroundRepeat RDLBackgroundRepeatFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromBackgroundRepeat(RDLBackgroundRepeat v);
RDLKIT_EXPORT RDLBackgroundPosition RDLBackgroundPositionFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromBackgroundPosition(RDLBackgroundPosition v);
RDLKIT_EXPORT RDLTextEffect RDLTextEffectFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromTextEffect(RDLTextEffect v);
RDLKIT_EXPORT RDLUnicodeBiDi RDLUnicodeBiDiFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromUnicodeBiDi(RDLUnicodeBiDi v);
RDLKIT_EXPORT RDLListStyle RDLListStyleFromString(NSString *s);
RDLKIT_EXPORT RDLMarkupType RDLMarkupTypeFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromMarkupType(RDLMarkupType v);
RDLKIT_EXPORT NSString *RDLStringFromListStyle(RDLListStyle v);
RDLKIT_EXPORT NSString *RDLStringFromWritingMode(RDLWritingMode v);
RDLKIT_EXPORT NSString *RDLStringFromCalendar(RDLCalendar v);
RDLKIT_EXPORT RDLKeepWithGroup RDLKeepWithGroupFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromKeepWithGroup(RDLKeepWithGroup v);
RDLKIT_EXPORT RDLFilterOperator RDLFilterOperatorFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromFilterOperator(RDLFilterOperator v);
RDLKIT_EXPORT RDLSortDirection RDLSortDirectionFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromSortDirection(RDLSortDirection v);
RDLKIT_EXPORT RDLParameterDataType RDLParameterDataTypeFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromParameterDataType(RDLParameterDataType v);
RDLKIT_EXPORT RDLUsedInQuery RDLUsedInQueryFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromUsedInQuery(RDLUsedInQuery v);
RDLKIT_EXPORT RDLAutoBoolean RDLAutoBooleanFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromAutoBoolean(RDLAutoBoolean v);
RDLKIT_EXPORT RDLCommandType RDLCommandTypeFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromCommandType(RDLCommandType v);
RDLKIT_EXPORT RDLFieldDataType RDLFieldDataTypeFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromFieldDataType(RDLFieldDataType v);
RDLKIT_EXPORT RDLChartType RDLChartTypeFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromChartType(RDLChartType v);
RDLKIT_EXPORT RDLChartSubtype RDLChartSubtypeFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromChartSubtype(RDLChartSubtype v);
RDLKIT_EXPORT RDLChartLegendPosition RDLChartLegendPositionFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromChartLegendPosition(RDLChartLegendPosition v);
RDLKIT_EXPORT RDLChartPalette RDLChartPaletteFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromChartPalette(RDLChartPalette v);
RDLKIT_EXPORT RDLChartTickMarks RDLChartTickMarksFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromChartTickMarks(RDLChartTickMarks v);
// As "#rrggbb".
RDLKIT_EXPORT NSArray<NSString *> *RDLColorsForChartPalette(RDLChartPalette palette);

// The unit the author works in (rd:ReportUnitType); measurements carry their own units regardless.
typedef NS_ENUM(NSInteger, RDLReportUnit) {
  RDLReportUnitUnspecified = 0,
  RDLReportUnitInch,
  RDLReportUnitCentimeter,
};

RDLKIT_EXPORT RDLReportUnit RDLReportUnitFromString(NSString *name);
// "Inch" / "Cm", as rd:ReportUnitType writes them.
RDLKIT_EXPORT NSString *RDLStringFromReportUnit(RDLReportUnit unit);
// "in" / "cm"
RDLKIT_EXPORT NSString *RDLAbbreviationForReportUnit(RDLReportUnit unit);
// Geometry is held in inches throughout; these are the only conversions to and from the document unit.
RDLKIT_EXPORT double RDLUnitsFromInches(double inches, RDLReportUnit unit);
RDLKIT_EXPORT double RDLInchesFromUnits(double value, RDLReportUnit unit);

typedef NS_ENUM(NSInteger, RDLLengthUnit) {
  RDLLengthUnitUnspecified = 0,
  RDLLengthUnitPoint,
  RDLLengthUnitInch,
  RDLLengthUnitCentimeter,
  RDLLengthUnitMillimeter,
  RDLLengthUnitRDL,
};

@interface RDLLength : NSObject
@property (nonatomic, readonly) double value;
@property (nonatomic, readonly) RDLLengthUnit unit;
+ (instancetype)lengthWithValue:(double)value unit:(RDLLengthUnit)unit;
+ (instancetype)points:(double)points;
+ (instancetype)inches:(double)inches;
// nil for an empty string; an unrecognised unit is read as points, the RDL default.
+ (instancetype)lengthFromString:(NSString *)string;
// In the unit it was given in.
- (NSString *)stringValue;
- (CGFloat)points;
- (CGFloat)inches;
@end

// `value` is an embedded image's name, a path or URL, or an `=` expression yielding one.
@interface RDLBackgroundImage : NSObject
@property (nonatomic, assign) RDLImageSource source;
@property (nonatomic, strong) RDLValue *value;
@property (nonatomic, copy) NSString *mimeType;
@property (nonatomic, assign) RDLBackgroundRepeat repeat;
@property (nonatomic, assign) RDLBackgroundPosition position;
// Carried for the round trip; not drawn.
@property (nonatomic, copy) NSString *transparentColor;
@end

@interface RDLStyleExpressions : NSObject
@property (nonatomic, strong) RDLExpr *fontFamily;
@property (nonatomic, strong) RDLExpr *fontSize;
@property (nonatomic, strong) RDLExpr *fontWeight;
@property (nonatomic, strong) RDLExpr *fontStyle;
@property (nonatomic, strong) RDLExpr *color;
@property (nonatomic, strong) RDLExpr *backgroundColor;
@property (nonatomic, strong) RDLExpr *textAlign;
@property (nonatomic, strong) RDLExpr *verticalAlign;
@property (nonatomic, strong) RDLExpr *textDecoration;
@property (nonatomic, strong) RDLExpr *format;
@property (nonatomic, strong) RDLExpr *language;
@property (nonatomic, strong) RDLExpr *paddingLeft;
@property (nonatomic, strong) RDLExpr *paddingRight;
@property (nonatomic, strong) RDLExpr *paddingTop;
@property (nonatomic, strong) RDLExpr *paddingBottom;
@property (nonatomic, strong) RDLExpr *lineHeight;
@property (nonatomic, strong) RDLExpr *writingMode;
@property (nonatomic, strong) RDLExpr *direction;
@property (nonatomic, strong) RDLExpr *backgroundGradientType;
@property (nonatomic, strong) RDLExpr *backgroundGradientEndColor;
@property (nonatomic, strong) RDLExpr *textEffect;
@property (nonatomic, strong) RDLExpr *shadowColor;
@property (nonatomic, strong) RDLExpr *shadowOffset;
@property (nonatomic, strong) RDLExpr *unicodeBiDi;
@property (nonatomic, strong) RDLExpr *calendar;
@property (nonatomic, strong) RDLExpr *numeralLanguage;
@property (nonatomic, strong) RDLExpr *numeralVariant;
// YES when no property carries an expression.
- (BOOL)isEmpty;
@end

@interface RDLBorderExpressions : NSObject
@property (nonatomic, strong) RDLExpr *style;
@property (nonatomic, strong) RDLExpr *width;
@property (nonatomic, strong) RDLExpr *color;
- (BOOL)isEmpty;
@end

typedef NS_ENUM(NSInteger, RDLBoxEdge) {
  RDLBoxEdgeUnspecified = 0,
  RDLBoxEdgeTop,
  RDLBoxEdgeBottom,
  RDLBoxEdgeLeft,
  RDLBoxEdgeRight,
};

@interface RDLBorder : NSObject
@property (nonatomic, assign) RDLBorderStyle style;
@property (nonatomic, strong) RDLLength *width;
@property (nonatomic, copy) NSString *color;
// nil on a border with no computed property.
@property (nonatomic, strong) RDLBorderExpressions *expressions;
+ (instancetype)none;
+ (instancetype)solidColor:(NSString *)color;
@end

@interface RDLStyle : NSObject
@property (nonatomic, copy) NSString *fontFamily;
@property (nonatomic, strong) RDLLength *fontSize;
@property (nonatomic, assign) RDLFontWeight fontWeight;
@property (nonatomic, assign) RDLFontStyle fontStyle;
@property (nonatomic, copy) NSString *color;
@property (nonatomic, copy) NSString *backgroundColor;
@property (nonatomic, assign) RDLTextAlign textAlign;
@property (nonatomic, assign) RDLVerticalAlign verticalAlign;
@property (nonatomic, assign) RDLTextDecoration textDecoration;
@property (nonatomic, copy) NSString *format;
// "en-US", "de-DE"; empty means inherited.
@property (nonatomic, copy) NSString *language;
@property (nonatomic, strong) RDLLength *paddingLeft, *paddingRight, *paddingTop, *paddingBottom;
// nil means the font's own.
@property (nonatomic, strong) RDLLength *lineHeight;
@property (nonatomic, assign) RDLLayoutDirection direction;
@property (nonatomic, assign) RDLWritingMode writingMode;
@property (nonatomic, assign) RDLGradientType backgroundGradientType;
@property (nonatomic, copy) NSString *backgroundGradientEndColor;
@property (nonatomic, strong) RDLBackgroundImage *backgroundImage;
@property (nonatomic, assign) RDLTextEffect textEffect;
@property (nonatomic, copy) NSString *shadowColor;
@property (nonatomic, strong) RDLLength *shadowOffset;
@property (nonatomic, assign) RDLUnicodeBiDi unicodeBiDi;
// Unspecified, nil and 0 are unset: the culture's calendar, the Language, and 1.
@property (nonatomic, assign) RDLCalendar calendar;
@property (nonatomic, copy) NSString *numeralLanguage;
@property (nonatomic, assign) NSInteger numeralVariant;
@property (nonatomic, strong) RDLBorder *border;
@property (nonatomic, strong) RDLBorder *borderLeft, *borderRight, *borderTop, *borderBottom;
// The edge's own border when it has a style, else `border`; nil when neither draws.
- (RDLBorder *)borderForEdge:(RDLBoxEdge)edge;
// nil on a style with no computed property.
@property (nonatomic, strong) RDLStyleExpressions *expressions;
+ (instancetype)defaultStyle;
// Rich-text run styles are sparse: unset fields inherit from `base`.
+ (RDLStyle *)styleByMerging:(RDLStyle *)run over:(RDLStyle *)base;
@end

// When a Textbox's `paragraphs` is nil its plain `value` is used.
@interface RDLTextRun : NSObject
@property (nonatomic, strong) RDLValue *value;  // text or an expression; nil for none
@property (nonatomic, strong) RDLStyle *style; // sparse; nil = inherit textbox style
// Each a literal or an expression, nil for none; evaluated text on a laid-out run.
@property (nonatomic, strong) RDLValue *label;
@property (nonatomic, strong) RDLValue *toolTip;
@property (nonatomic, strong) RDLValue *hyperlink;
@property (nonatomic, assign) RDLMarkupType markupType;
// What plain `value` text has nowhere to keep.
- (BOOL)hasOwnProperties;
// Not its value or style.
- (void)takeOwnPropertiesFrom:(RDLTextRun *)other;
@end

// Style is sparse, nil = inherit.
@interface RDLParagraphLayout : NSObject
@property (nonatomic, strong) RDLStyle *style;
// A negative HangingIndent indents the first line instead. nil means none.
@property (nonatomic, strong) RDLLength *leftIndent, *rightIndent, *hangingIndent;
@property (nonatomic, strong) RDLLength *spaceBefore, *spaceAfter;
// ListLevel is 1 at the top.
@property (nonatomic, assign) RDLListStyle listStyle;
@property (nonatomic, assign) NSInteger listLevel;
- (BOOL)hasOwnLayout;
// Not its style.
- (void)takeLayoutFrom:(RDLParagraphLayout *)other;
@end

@interface RDLParagraph : RDLParagraphLayout
@property (nonatomic, strong) NSMutableArray<RDLTextRun *> *runs;
@end

@class RDLTablixBody;
@class RDLLaidOutParagraph;
@class RDLTablixHierarchy;
@class RDLFilter;
@class RDLSortExpression;

// Abstract: one subclass per RDL element.
@interface RDLItem : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) CGFloat top, left, width, height;
@property (nonatomic, assign) NSInteger zIndex;
@property (nonatomic, strong) RDLStyle *style;
// "true"/"false", or an expression evaluated per instance.
@property (nonatomic, strong) RDLValue *hidden;
// Interactive only, carried for drill-down; `hidden` still decides paper output.
@property (nonatomic, copy) NSString *toggleItem;
// A URL, or an expression yielding one.
@property (nonatomic, strong) RDLValue *hyperlink;
// MS-RDL puts these on rectangles and data regions only; harmless elsewhere.
@property (nonatomic, assign) BOOL keepTogether;
@property (nonatomic, assign) RDLPageBreakLocation pageBreak;
@property (nonatomic, assign) BOOL resetPageNumber; // PageBreak/ResetPageNumber (2010)
// True means the break does not happen.
@property (nonatomic, strong) RDLValue *pageBreakDisabled;
// A child of the data region, not of PageBreak; what Globals!PageName reads.
@property (nonatomic, strong) RDLValue *pageName;
// For messages and the writer only; test kinds with -isKindOfClass:.
@property (nonatomic, readonly) NSString *rdlElementName;
// Empty except on a Rectangle.
@property (nonatomic, readonly) NSArray<RDLItem *> *childItems;
// Including a tablix's cells, corner and headers.
- (NSArray<RDLItem *> *)itemsIncludingNested;
// Weak; stamped by -[RDLReport adoptItems], so nil on an item built in isolation.
@property (nonatomic, weak) RDLReport *report;
@end

@interface RDLTextbox : RDLItem
// nil for an empty box or one whose `paragraphs` say it.
@property (nonatomic, strong) RDLValue *value;
// nil when the box is one plain `value`.
@property (nonatomic, strong) NSMutableArray<RDLParagraph *> *paragraphs;
@property (nonatomic, assign) BOOL canGrow;
// What is directly below moves up.
@property (nonatomic, assign) BOOL canShrink;
// The group or dataset scope; nil when repeated values are shown.
@property (nonatomic, copy) NSString *hideDuplicates;
// Expressions as their source; nil when there are none.
- (NSArray<RDLLaidOutParagraph *> *)paragraphsAsWritten;
// A line per paragraph; @"" for an empty box.
- (NSString *)textAsWritten;
// The same, each run as its placeholder (-[RDLValue placeholder]), as the design surface shows it.
- (NSArray<RDLLaidOutParagraph *> *)paragraphsAsDesigned;
- (NSString *)textAsDesigned;
@end

@interface RDLLine : RDLItem
@end

@interface RDLRectangle : RDLItem
@property (nonatomic, strong) NSMutableArray<RDLItem *> *items;
@end

@interface RDLImage : RDLItem
// The image name, or an `=` expression yielding one.
@property (nonatomic, strong) RDLValue *value;
@property (nonatomic, assign) RDLImageSource source;
@property (nonatomic, assign) RDLImageSizing sizing;
// MS-RDL ignores it for any source but Database.
@property (nonatomic, copy) NSString *mimeType;
@end

// A CustomReportItem's custom property: its Name and its Value, which may be an expression.
@interface RDLCustomProperty : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) RDLValue *value;
+ (instancetype)propertyNamed:(NSString *)name value:(RDLValue *)value;
@end

// A QR or bar code: a CustomReportItem of a Type this kit draws, saying its text in the custom property Code
// (ITF14 for an ITF-14).
@interface RDLBarcode : RDLItem
@property (nonatomic, assign) RDLBarcodeSymbology symbology;
@property (nonatomic, strong) RDLValue *value;
// The printer's dots per inch, in the custom property Resolution: modules are then whole dots. nil fills the box.
@property (nonatomic, strong) RDLValue *resolution;
// The custom properties this kit does not read, written back as they came.
@property (nonatomic, copy) NSArray<RDLCustomProperty *> *otherProperties;
@end

// `name` is the subreport's parameter; `value` is evaluated where the Subreport sits.
@interface RDLSubreportParameter : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) RDLValue *value;
// nil means always passed.
@property (nonatomic, strong) RDLValue *omit;
@end

// RDLSubreportLoader resolves `reportName` and sets `definition`, as RDLDataBinder sets a dataset's rows.
@interface RDLSubreport : RDLItem
// "Crates", "detail/Crates" or "/detail/Crates"; required by the spec.
@property (nonatomic, copy) NSString *reportName;
@property (nonatomic, strong) NSMutableArray<RDLSubreportParameter *> *parameters;
@property (nonatomic, copy) NSString *noRowsMessage;
// Carried for the round trip; meaningless to a local viewer.
@property (nonatomic, assign) BOOL mergeTransactions;
@property (nonatomic, assign) BOOL omitBorderOnPageBreak;
// Never written; nil renders as the spec's "Error: Subreport could not be shown".
@property (nonatomic, strong) RDLReport *definition;
@end

// Read but not rendered.
typedef NS_ENUM(NSInteger, RDLUnsupportedItemKind) {
  RDLUnsupportedItemKindUnspecified = 0,
  RDLUnsupportedItemKindGaugePanel,
  RDLUnsupportedItemKindMap,
  RDLUnsupportedItemKindCustomReportItem,
};
RDLKIT_EXPORT RDLUnsupportedItemKind RDLUnsupportedItemKindFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromUnsupportedItemKind(RDLUnsupportedItemKind kind);

// Kept as a placeholder with a warning rather than refusing the file.
@interface RDLUnsupportedItem : RDLItem
@property (nonatomic, assign) RDLUnsupportedItemKind kind;
// Written back verbatim, so a save loses nothing.
@property (nonatomic, copy) NSString *sourceXML;
// e.g. "QrCode".
@property (nonatomic, copy) NSString *customType;
// What SSRS draws when the custom type is not installed; nil when there is none.
@property (nonatomic, strong) RDLItem *altItem;
@end

@interface RDLDataRegion : RDLItem
@property (nonatomic, copy) NSString *dataSetName;
@property (nonatomic, strong) NSMutableArray<RDLFilter *> *filters;
@property (nonatomic, strong) NSMutableArray<RDLSortExpression *> *sortExpressions;
@end

// Categories or series, one shape for both as in MS-RDL.
@interface RDLChartMember : NSObject
@property (nonatomic, copy) NSString *groupName;
@property (nonatomic, strong) NSMutableArray<RDLValue *> *groupExpressions;
// Keys worked out in each instance's scope; row order when there are none.
@property (nonatomic, strong) NSMutableArray<RDLSortExpression *> *sortExpressions;
// Defaults to the group expression.
@property (nonatomic, strong) RDLValue *label;
// A year's quarters, a kind's regions.
@property (nonatomic, strong) NSMutableArray<RDLChartMember *> *members;
@end

// Outside is for pies and doughnuts; anywhere else it means Top.
typedef NS_ENUM(NSInteger, RDLChartDataLabelPosition) {
  RDLChartDataLabelPositionUnspecified = 0,
  RDLChartDataLabelPositionAuto,
  RDLChartDataLabelPositionTop,
  RDLChartDataLabelPositionTopLeft,
  RDLChartDataLabelPositionTopRight,
  RDLChartDataLabelPositionLeft,
  RDLChartDataLabelPositionCenter,
  RDLChartDataLabelPositionRight,
  RDLChartDataLabelPositionBottomRight,
  RDLChartDataLabelPositionBottom,
  RDLChartDataLabelPositionBottomLeft,
  RDLChartDataLabelPositionOutside,
};
RDLKIT_EXPORT RDLChartDataLabelPosition RDLChartDataLabelPositionFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromChartDataLabelPosition(RDLChartDataLabelPosition v);

@interface RDLChartDataLabel : NSObject
// Hidden unless it says Visible.
@property (nonatomic, assign) BOOL visible;
// Chart keywords such as #VALY or #PERCENT{P0} expand per point; nil or UseValueAsLabel shows the value in the label's Format.
@property (nonatomic, strong) RDLValue *label;
@property (nonatomic, assign) BOOL useValueAsLabel;
@property (nonatomic, assign) RDLChartDataLabelPosition position;
// Degrees. Read and written; not drawn.
@property (nonatomic, assign) NSInteger rotation;
// Sparse: Format, font and colour. nil for the chart's own.
@property (nonatomic, strong) RDLStyle *style;
@end

typedef NS_ENUM(NSInteger, RDLChartLegendLayout) {
  RDLChartLegendLayoutUnspecified = 0,
  RDLChartLegendLayoutAutoTable,
  RDLChartLegendLayoutColumn,
  RDLChartLegendLayoutRow,
  RDLChartLegendLayoutWideTable,
  RDLChartLegendLayoutTallTable,
};
RDLKIT_EXPORT RDLChartLegendLayout RDLChartLegendLayoutFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromChartLegendLayout(RDLChartLegendLayout v);

typedef NS_ENUM(NSInteger, RDLChartTitlePosition) {
  RDLChartTitlePositionUnspecified = 0,
  RDLChartTitlePositionTopCenter,
  RDLChartTitlePositionTopLeft,
  RDLChartTitlePositionTopRight,
  RDLChartTitlePositionLeftTop,
  RDLChartTitlePositionLeftCenter,
  RDLChartTitlePositionLeftBottom,
  RDLChartTitlePositionRightTop,
  RDLChartTitlePositionRightCenter,
  RDLChartTitlePositionRightBottom,
  RDLChartTitlePositionBottomRight,
  RDLChartTitlePositionBottomCenter,
  RDLChartTitlePositionBottomLeft,
};
RDLKIT_EXPORT RDLChartTitlePosition RDLChartTitlePositionFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromChartTitlePosition(RDLChartTitlePosition v);

// Near is the end the axis starts from.
typedef NS_ENUM(NSInteger, RDLChartAxisTitlePosition) {
  RDLChartAxisTitlePositionUnspecified = 0,
  RDLChartAxisTitlePositionCenter,
  RDLChartAxisTitlePositionNear,
  RDLChartAxisTitlePositionFar,
};
RDLKIT_EXPORT RDLChartAxisTitlePosition RDLChartAxisTitlePositionFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromChartAxisTitlePosition(RDLChartAxisTitlePosition v);

// Auto leaves it to the kind of chart.
typedef NS_ENUM(NSInteger, RDLChartAxisMargin) {
  RDLChartAxisMarginUnspecified = 0,
  RDLChartAxisMarginAuto,
  RDLChartAxisMarginTrue,
  RDLChartAxisMarginFalse,
};
RDLKIT_EXPORT RDLChartAxisMargin RDLChartAxisMarginFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromChartAxisMargin(RDLChartAxisMargin v);

// Default is the left, or under the bars; Opposite is the right or the top.
typedef NS_ENUM(NSInteger, RDLChartAxisLocation) {
  RDLChartAxisLocationUnspecified = 0,
  RDLChartAxisLocationDefault,
  RDLChartAxisLocationOpposite,
};
RDLKIT_EXPORT RDLChartAxisLocation RDLChartAxisLocationFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromChartAxisLocation(RDLChartAxisLocation v);

// Auto gives each series the next shape in turn.
typedef NS_ENUM(NSInteger, RDLChartMarkerType) {
  RDLChartMarkerTypeUnspecified = 0,
  RDLChartMarkerTypeNone,
  RDLChartMarkerTypeSquare,
  RDLChartMarkerTypeCircle,
  RDLChartMarkerTypeDiamond,
  RDLChartMarkerTypeTriangle,
  RDLChartMarkerTypeCross,
  RDLChartMarkerTypeStar4,
  RDLChartMarkerTypeStar5,
  RDLChartMarkerTypeStar6,
  RDLChartMarkerTypeStar10,
  RDLChartMarkerTypeAuto,
};
RDLKIT_EXPORT RDLChartMarkerType RDLChartMarkerTypeFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromChartMarkerType(RDLChartMarkerType v);

// Size is an RdlSize or an expression, nil for 3.75pt; Style's Color fills it.
@interface RDLChartMarker : NSObject
@property (nonatomic, assign) RDLChartMarkerType type;
@property (nonatomic, strong) RDLValue *size;
@property (nonatomic, strong) RDLStyle *style;
@end

@interface RDLChartAxis : NSObject
@property (nonatomic, assign) BOOL hidden;
@property (nonatomic, strong) RDLValue *title;
@property (nonatomic, assign) BOOL showMajorGridLines;
@property (nonatomic, assign) RDLChartTickMarks majorTickMarks;
@property (nonatomic, strong) RDLValue *minimum, *maximum, *majorInterval;
// Minor ones are off unless enabled. Interval nil is the axis'; tick Length is a percentage of the chart, nil for 1.
@property (nonatomic, assign) BOOL showMinorGridLines;
@property (nonatomic, assign) RDLChartTickMarks minorTickMarks;
@property (nonatomic, strong) RDLValue *majorGridLinesInterval, *minorGridLinesInterval;
@property (nonatomic, strong) RDLValue *majorTickMarksInterval, *minorTickMarksInterval;
@property (nonatomic, strong) RDLValue *majorTickMarksLength, *minorTickMarksLength;
@property (nonatomic, strong) RDLStyle *majorGridLinesStyle, *minorGridLinesStyle;
@property (nonatomic, assign) RDLChartAxisMargin margin;
// In the axis' own units; nil or 0 for one at every Interval.
@property (nonatomic, strong) RDLValue *labelInterval;
// Numeric and spaced by value; otherwise categories are evenly spaced in order.
@property (nonatomic, assign) BOOL scalar;
// Labels' font and colour, and a value axis' number Format. Sparse; nil for the chart's own.
@property (nonatomic, strong) RDLStyle *style;
@property (nonatomic, strong) RDLStyle *titleStyle;
@property (nonatomic, assign) RDLChartAxisTitlePosition titlePosition;
// What a series names to be plotted against it; nil where it has none.
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) RDLChartAxisLocation location;
@end

// A series grouping multiplies it into several drawn series at layout.
@interface RDLChartSeries : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) RDLValue *value; // Y
@property (nonatomic, strong) RDLValue *x;     // Scatter / Bubble
@property (nonatomic, strong) RDLValue *size;  // Bubble
// Start and End are a stock's open and close; nil where the file has none.
@property (nonatomic, strong) RDLValue *high, *low, *start, *end;
// A per-series type makes a combination chart; Unspecified follows the chart's (see -[RDLChart typeOfSeries:]).
@property (nonatomic, assign) RDLChartType type;
@property (nonatomic, assign) RDLChartSubtype subtype;
// The series' label for every point; the data point's wins. nil where the file has none.
@property (nonatomic, strong) RDLChartDataLabel *dataLabel;
@property (nonatomic, strong) RDLChartDataLabel *seriesDataLabel;
// A Color fills the points over the palette's; a data point's may be per-point. Sparse; nil for none.
@property (nonatomic, strong) RDLStyle *style;
@property (nonatomic, strong) RDLStyle *pointStyle;
// The series' marker for every point; the data point's wins. nil where the file has none.
@property (nonatomic, strong) RDLChartMarker *marker;
@property (nonatomic, strong) RDLChartMarker *seriesMarker;
// nil for the first.
@property (nonatomic, copy) NSString *valueAxisName;
@end

@interface RDLChart : RDLDataRegion
@property (nonatomic, assign) RDLChartType chartType;
@property (nonatomic, assign) RDLChartSubtype subtype;
@property (nonatomic, assign) RDLChartPalette palette;
// Each a colour or an expression yielding one.
@property (nonatomic, strong) NSMutableArray<RDLValue *> *customPaletteColors;
@property (nonatomic, strong) RDLValue *chartTitle;
@property (nonatomic, strong) NSMutableArray<RDLChartMember *> *categoryMembers;
@property (nonatomic, strong) NSMutableArray<RDLChartMember *> *seriesMembers;
@property (nonatomic, strong) NSMutableArray<RDLChartSeries *> *series;
@property (nonatomic, strong) RDLChartAxis *categoryAxis;
@property (nonatomic, strong) RDLChartAxis *valueAxis;
// In ChartValueAxes order, after the first.
@property (nonatomic, strong) NSMutableArray<RDLChartAxis *> *secondaryValueAxes;
@property (nonatomic, assign) BOOL legendHidden;
@property (nonatomic, assign) RDLChartLegendPosition legendPosition;
@property (nonatomic, assign) RDLChartLegendLayout legendLayout;
// Sparse; nil for none.
@property (nonatomic, strong) RDLStyle *legendStyle;
// The first ChartTitle's.
@property (nonatomic, strong) RDLStyle *titleStyle;
@property (nonatomic, assign) RDLChartTitlePosition titlePosition;
// nil where the chart has none.
@property (nonatomic, strong) RDLValue *noDataMessage;
@property (nonatomic, strong) RDLStyle *noDataMessageStyle;
@property (nonatomic, assign) RDLChartTitlePosition noDataMessagePosition;
@property (nonatomic, assign) BOOL noDataMessageHidden;

// 0 for the first (and for a nil name), 1 onwards for the secondary ones; NSNotFound when there is no such axis.
- (NSUInteger)indexOfValueAxisNamed:(NSString *)name;

// The chart's when the series names no type.
- (RDLChartType)typeOfSeries:(RDLChartSeries *)series;
- (RDLChartSubtype)subtypeOfSeries:(RDLChartSeries *)series;

// Following each first member down while it has a Group.
- (NSArray<RDLChartMember *> *)categoryGroups;
- (NSArray<RDLChartMember *> *)seriesGroups;

// Designer conveniences projected onto the structures above, which stay the only stored truth.
@property (nonatomic, copy) NSString *categoryField;
@property (nonatomic, copy) NSString *valueField;
@property (nonatomic, copy) NSString *seriesField;
@property (nonatomic, copy) NSString *title;
@end

@class RDLTablixCell;

// Builder input for -[RDLTablix rebuildTablix].
typedef NS_ENUM(NSInteger, RDLTablixColumnKind) {
  RDLTablixColumnKindText = 0,
  // A master-detail table's last column.
  RDLTablixColumnKindSubreport,
};

@interface RDLTablixColumnSpec : NSObject <NSCopying>
+ (instancetype)columnWithHeader:(NSString *)header value:(NSString *)value width:(CGFloat)width;
@property (nonatomic, copy) NSString *header;
// A literal or an `=` expression, Fields!X.Value usually.
@property (nonatomic, copy) NSString *value;
// Inches; 0 or less takes the builder's default.
@property (nonatomic, assign) CGFloat width;
// Unspecified aligns by the kind of value.
@property (nonatomic, assign) RDLTextAlign align;
// "Sum", "Avg"; nil for no total.
@property (nonatomic, copy) NSString *aggregate;
@property (nonatomic, assign) RDLTablixColumnKind kind;
@property (nonatomic, copy) NSString *report;
// nil when `value` reads no field.
@property (nonatomic, readonly, copy) NSString *field;
@end

@interface RDLTablix : RDLDataRegion
@property (nonatomic, strong) RDLTablixBody *tablixBody;
@property (nonatomic, strong) RDLTablixHierarchy *columnHierarchy;
@property (nonatomic, strong) RDLTablixHierarchy *rowHierarchy;
@property (nonatomic, copy) NSString *noRowsMessage;
@property (nonatomic, assign) RDLLayoutDirection layoutDirection;
// Puts a matrix's outer column groups over its corner; 0, the default, draws all after.
@property (nonatomic, assign) NSInteger groupsBeforeRowHeaders;
@property (nonatomic, assign) BOOL repeatColumnHeaders;
@property (nonatomic, assign) BOOL repeatRowHeaders;
// Interactive only: carried for the round trip; paginated backends ignore them.
@property (nonatomic, assign) BOOL fixedColumnHeaders;
@property (nonatomic, assign) BOOL fixedRowHeaders;
// By default each page's part of the tablix is boxed.
@property (nonatomic, assign) BOOL omitBorderOnPageBreak;
@property (nonatomic, strong) NSMutableArray *cornerRows; // NSArray of NSArray of RDLTablixCell
// Builder input, not read from a file nor kept in step with later edits; setting it has no side effect until -rebuildTablix.
@property (nonatomic, copy) NSArray<RDLTablixColumnSpec *> *columnSpecs;
@property (nonatomic, assign) CGFloat headerHeight;
@property (nonatomic, assign) CGFloat rowHeight;
// Outermost first. Builder inputs, like columnSpecs.
@property (nonatomic, copy) NSArray<NSString *> *rowGroups;
@property (nonatomic, copy) NSArray<NSString *> *columnGroups;
@property (nonatomic, assign) BOOL showGrandTotal; // trailing static total row
// One per row-header level; none for an ungrouped table.
- (NSArray<NSNumber *> *)rowHeaderColumnWidths;
// A crosstab's column-group heading rows; a table has none.
- (NSArray<NSNumber *> *)columnHeaderRowHeights;
// Replaces body, hierarchies and corner; for a new tablix only.
- (void)rebuildTablix;
// NO when it is not one of this tablix's body cells.
- (BOOL)getRow:(NSUInteger *)row column:(NSUInteger *)column ofCell:(RDLTablixCell *)cell;
// NO when it is not one of this tablix's corner cells.
- (BOOL)getCornerRow:(NSUInteger *)row column:(NSUInteger *)column ofCell:(RDLTablixCell *)cell;
// Including one above or to the left spanning over it, whose position goes in `originRow`/`originColumn`. nil past the body.
- (RDLTablixCell *)cellCoveringRow:(NSUInteger)row
                            column:(NSUInteger)column
                         originRow:(NSUInteger *)originRow
                      originColumn:(NSUInteger *)originColumn;
// Positional mismatches MS-RDL would reject; empty when consistent.
- (NSArray<NSString *> *)structuralProblems;
@end

@interface RDLTablixColumn : NSObject
@property (nonatomic, assign) CGFloat width;
@end

@interface RDLTablixCell : NSObject
@property (nonatomic, strong) RDLItem *item; // CellContents ReportItem
@property (nonatomic, assign) NSInteger colSpan;
@property (nonatomic, assign) NSInteger rowSpan;
@end

@interface RDLTablixRow : NSObject
@property (nonatomic, assign) CGFloat height;
@property (nonatomic, strong) NSMutableArray<RDLTablixCell *> *cells;
@end

@interface RDLTablixBody : NSObject
@property (nonatomic, strong) NSMutableArray<RDLTablixColumn *> *columns;
@property (nonatomic, strong) NSMutableArray<RDLTablixRow *> *rows;
@end

@interface RDLFilter : NSObject
@property (nonatomic, strong) RDLValue *expression;
@property (nonatomic, assign) RDLFilterOperator oper;
@property (nonatomic, strong) NSMutableArray<RDLValue *> *values;
@end

@interface RDLSortExpression : NSObject
@property (nonatomic, strong) RDLValue *expression;
@property (nonatomic, assign) RDLSortDirection direction;
@end

@interface RDLTablixHeader : NSObject
@property (nonatomic, assign) CGFloat size;
@property (nonatomic, strong) RDLItem *item;
@end

// Worked out once for the report or per group instance; read as Variables!Name.Value.
@interface RDLVariable : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) RDLValue *value;
// Carried for the round trip; this kit runs no code that could change it.
@property (nonatomic, assign) BOOL writable;
@end

@interface RDLTablixMember : NSObject
@property (nonatomic, copy) NSString *groupName; // nil / empty = static member
@property (nonatomic, strong) RDLValue *hidden;  // Visibility/Hidden
// Interactive rendering only.
@property (nonatomic, copy) NSString *toggleItem;
// Keeps a subtotal or header row from being drawn over nothing.
@property (nonatomic, assign) BOOL hideIfNoRows;
@property (nonatomic, strong) NSMutableArray<RDLValue *> *groupExpressions;
// This row's parent key, making a recursive hierarchy where Level() is the depth. nil for an ordinary group.
@property (nonatomic, strong) RDLValue *parentExpression;
@property (nonatomic, strong) NSMutableArray<RDLSortExpression *> *sortExpressions;
@property (nonatomic, strong) NSMutableArray<RDLFilter *> *filters;
@property (nonatomic, strong) RDLTablixHeader *header;
@property (nonatomic, assign) RDLPageBreakLocation pageBreak;
@property (nonatomic, assign) BOOL resetPageNumber; // PageBreak/ResetPageNumber (2010)
// True means the break does not happen.
@property (nonatomic, strong) RDLValue *pageBreakDisabled;
// A child of the data region, not of PageBreak; what Globals!PageName reads.
@property (nonatomic, strong) RDLValue *pageName;
// Worked out for each instance of the group.
@property (nonatomic, strong) NSMutableArray<RDLVariable *> *variables;
@property (nonatomic, assign) BOOL keepTogether;
@property (nonatomic, assign) BOOL repeatOnNewPage;
// Interactive only; paginated backends ignore it, as SSRS does (RepeatOnNewPage applies there).
@property (nonatomic, assign) BOOL fixedData;
@property (nonatomic, assign) RDLKeepWithGroup keepWithGroup;
@property (nonatomic, strong) NSMutableArray<RDLTablixMember *> *members;
// MS-RDL matches body rows (or columns) to these by position alone.
- (NSArray<RDLTablixMember *> *)leafMembers;
+ (NSArray<RDLTablixMember *> *)leafMembersOf:(NSArray<RDLTablixMember *> *)members;
@end

@interface RDLTablixHierarchy : NSObject
@property (nonatomic, strong) NSMutableArray<RDLTablixMember *> *members;
// Leaf i owns body row or column i.
- (NSArray<RDLTablixMember *> *)leafMembers;
// {NSNotFound, 0} when the member is not in this hierarchy.
- (NSRange)leafRangeOfMember:(RDLTablixMember *)member;
// `member` last; nil when it is not in this hierarchy.
- (NSArray<RDLTablixMember *> *)pathToMember:(RDLTablixMember *)member;
// The owning leaf last; nil past the last leaf.
- (NSArray<RDLTablixMember *> *)pathToLeaf:(NSUInteger)leaf;
// Outermost first; a member without a header adds no level.
- (NSArray<NSNumber *> *)headerLevelSizes;
// How many members above it have a header; NSNotFound when it is not in this hierarchy.
- (NSUInteger)headerLevelOfMember:(RDLTablixMember *)member;
// nil when no member on the way has a header at that level.
- (RDLTablixMember *)memberWithHeaderAtLevel:(NSUInteger)level onPathToLeaf:(NSUInteger)leaf;
@end

// PageSection (PageHeader / PageFooter) and Body.
@interface RDLBand : NSObject
@property (nonatomic, assign) CGFloat height;
@property (nonatomic, strong) NSMutableArray<RDLItem *> *items;
@property (nonatomic, assign) BOOL printOnFirstPage;
@property (nonatomic, assign) BOOL printOnLastPage;
@property (nonatomic, strong) RDLStyle *style; // Body/section Style (background, border)
@end

// Copyable so an editor can snapshot a field: the views edit the objects in place.
@interface RDLField : NSObject <NSCopying>
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *dataField;
// nil for a plain field.
@property (nonatomic, strong) RDLValue *value;
@property (nonatomic, assign) RDLFieldDataType dataType;
// RDL gives a Field a DataField or a Value, never both.
@property (nonatomic, readonly) BOOL isCalculated;
// DataField, or the name when none; nil for a calculated field. Name and DataField often differ.
- (NSString *)rowKey;
@end

@interface RDLEmbeddedImage : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *mimeType;
@property (nonatomic, strong) NSData *imageData;
@end

@class RDLDataSource;

// May read the report's parameters only: no field, report item or aggregate.
@interface RDLQueryParameter : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) RDLValue *value;
// String when unset.
@property (nonatomic, assign) RDLParameterDataType dataType;
@end

@interface RDLDataSet : NSObject
@property (nonatomic, copy) NSString *name;
// By name: the link RDL writes, surviving copies, undone removals and missing sources.
@property (nonatomic, copy) NSString *dataSourceName;
// Weak; setting it sets the name, setting another name drops it. Filled by -resolveDataSources.
@property (nonatomic, weak) RDLDataSource *dataSource;
@property (nonatomic, copy) NSString *commandText;
// MS-RDL has no bare-name form of a field.
@property (nonatomic, copy) NSArray<RDLField *> *fields;

- (NSArray<NSString *> *)fieldNames;
// Each an RDLField of unknown type, replacing `fields`.
- (void)setFieldNames:(NSArray<NSString *> *)names;
@property (nonatomic, strong) NSMutableArray<RDLFilter *> *filters;
// In the order they are written.
@property (nonatomic, copy) NSArray<RDLQueryParameter *> *queryParameters;
@property (nonatomic, assign) RDLCommandType commandType;
// Seconds; 0 is none.
@property (nonatomic, assign) NSInteger timeout;
// How text compares in filters, sorts and groups.
@property (nonatomic, assign) RDLAutoBoolean caseSensitivity;
@property (nonatomic, assign) RDLAutoBoolean accentSensitivity;
@property (nonatomic, assign) RDLAutoBoolean kanatypeSensitivity;
@property (nonatomic, assign) RDLAutoBoolean widthSensitivity;
@property (nonatomic, assign) RDLAutoBoolean interpretSubtotalsAsDetails;
// e.g. Latin1_General; nil for the report's Language.
@property (nonatomic, copy) NSString *collation;
// NSDictionaries keyed by each field's DataField, or KVC-compliant objects.
@property (nonatomic, strong) NSArray *rows;
// Case-insensitive, as RDL matches field names.
- (RDLField *)fieldNamed:(NSString *)name;
// The declared field's DataField, else the name itself, so undeclared host fields still read.
- (NSString *)rowKeyForFieldNamed:(NSString *)name;
@end

@interface RDLDataSource : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *dataProvider;
@property (nonatomic, copy) NSString *connectString;
@end

// ValueField's values, and for valid values LabelField's as their labels.
@interface RDLDataSetReference : NSObject
@property (nonatomic, copy) NSString *dataSetName;
@property (nonatomic, copy) NSString *valueField;
@property (nonatomic, copy) NSString *labelField;
@end

@interface RDLParameter : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) RDLParameterDataType dataType;
// nil means no Prompt, so no value may be supplied; an empty prompt is still a prompt.
@property (nonatomic, copy) NSString *prompt;
// Asked for nowhere, though a host may still supply a value.
@property (nonatomic, assign) BOOL hidden;
// Whether "" is a value of a String parameter.
@property (nonatomic, assign) BOOL allowBlank;
@property (nonatomic, assign) RDLUsedInQuery usedInQuery;
// In place of the values written out.
@property (nonatomic, strong) RDLDataSetReference *defaultValuesReference;
@property (nonatomic, strong) RDLDataSetReference *validValuesReference;
@property (nonatomic, assign) BOOL nullable;
@property (nonatomic, assign) BOOL multiValue;
// All of them for MultiValue, the first otherwise; the one place a default is kept.
@property (nonatomic, strong) NSMutableArray<RDLValue *> *defaultValues;
// Reads and writes `defaultValues`, so the two cannot disagree.
@property (nonatomic, strong) RDLValue *defaultValue;
@property (nonatomic, strong) NSMutableArray<RDLValue *> *validValues;   // ValidValues/ParameterValues
// Keyed by the value's source text.
@property (nonatomic, strong) NSMutableDictionary<NSString *, RDLValue *> *validValueLabels;
// nil when the parameter gives it none.
- (RDLValue *)labelForValidValue:(NSString *)value;
@end

// A prompt's place in the parameter pane, counted from 0.
@interface RDLParameterCell : NSObject <NSCopying>
+ (instancetype)cellWithParameterName:(NSString *)name column:(NSUInteger)column row:(NSUInteger)row;
@property (nonatomic, copy) NSString *parameterName;
@property (nonatomic, assign) NSUInteger column, row;
@end

// ReportParametersLayout/GridLayoutDefinition (RDL 2016): the grid the parameter prompts sit in.
@interface RDLParameterLayout : NSObject <NSCopying>
// Report Builder's for a new report: four across, two down, nothing placed.
+ (instancetype)defaultLayout;
// At least 1 each.
@property (nonatomic, assign) NSUInteger numberOfColumns, numberOfRows;
// As written; may name parameters the report no longer has.
@property (nonatomic, copy) NSArray<RDLParameterCell *> *cells;
- (RDLParameterCell *)cellOfParameterNamed:(NSString *)name;
// nil for an empty cell.
- (NSString *)parameterNameAtColumn:(NSUInteger)column row:(NSUInteger)row;
// Each of `names` once: in its own cell, else the next free one row by row, rows added as needed; nothing else.
- (RDLParameterLayout *)layoutPlacingParameterNames:(NSArray<NSString *> *)names;
// NO for a cell outside the grid or taken by another.
- (BOOL)moveParameterNamed:(NSString *)name toColumn:(NSUInteger)column row:(NSUInteger)row;
- (void)renameParameterNamed:(NSString *)was to:(NSString *)name;
- (void)removeParameterNamed:(NSString *)name;
// At `index` (up to the count); the cells at and past it move along.
- (void)insertColumnAtIndex:(NSUInteger)index;
- (void)insertRowAtIndex:(NSUInteger)index;
// Only an empty one, and never the last: Report Builder will not drop a prompt with its row.
- (BOOL)canRemoveColumnAtIndex:(NSUInteger)index;
- (BOOL)canRemoveRowAtIndex:(NSUInteger)index;
- (BOOL)removeColumnAtIndex:(NSUInteger)index;
- (BOOL)removeRowAtIndex:(NSUInteger)index;
@end

// As MS-RDL gives it.
RDLKIT_EXPORT const CGFloat RDLDefaultColumnSpacing;

@class RDLItem;
RDLKIT_EXPORT NSArray<RDLItem *> *RDLItemsInPaintOrder(NSArray<RDLItem *> *items);

// Portrait, in inches: "A4 210 × 297 mm".
@interface RDLPaperSize : NSObject
+ (instancetype)paperNamed:(NSString *)name width:(CGFloat)width height:(CGFloat)height;
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly) CGFloat width;
@property (nonatomic, readonly) CGFloat height;
@end

@interface RDLPage : NSObject
@property (nonatomic, assign) CGFloat pageWidth, pageHeight;
@property (nonatomic, assign) CGFloat leftMargin, rightMargin, topMargin, bottomMargin;
// 1 and 0.5in by default; laid out for PDF, as SSRS does only in its page renderers.
@property (nonatomic, assign) NSInteger columns;
@property (nonatomic, assign) CGFloat columnSpacing;
// Painted inside the margins behind everything; nil when the report gives none.
@property (nonatomic, strong) RDLStyle *style;
// Here, not in the UI: the writer and layout care about the same numbers.
+ (NSArray<RDLPaperSize *> *)standardSizes;
// Either way up; nil for a custom size.
- (RDLPaperSize *)matchingStandardSize;
- (BOOL)isLandscape;
@end

// `parentPath` steps are "LocalName#n" or "LocalName[Name]#n". Plain data, not NSXMLNode, which crashed on teardown after outliving its document.
@interface RDLPreservedNode : NSObject
@property (nonatomic, copy) NSArray<NSString *> *parentPath;
// Element, attribute, text or comment.
@property (nonatomic, assign) NSXMLNodeKind kind;
// In the file's own spelling, prefix and all; empty for text and comments.
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *value;
// In file order.
@property (nonatomic, copy) NSArray<RDLPreservedNode *> *attributes;
@property (nonatomic, copy) NSArray<RDLPreservedNode *> *children;

+ (instancetype)pieceOfNode:(NSXMLNode *)node;
- (NSString *)attributeNamed:(NSString *)name;
@end

@interface RDLReport : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *author;
@property (nonatomic, copy) NSString *reportDescription;
// Inches unless the document says otherwise; changes no geometry.
@property (nonatomic, assign) RDLReportUnit unit;
// A code like "en-US" or an expression such as "=User!Language"; nil is the machine's locale, as in SSRS.
@property (nonatomic, strong) RDLValue *language;
// What Globals!PageName reads until a data region or group renames the page.
@property (nonatomic, strong) RDLValue *initialPageName;
// NO, the default, keeps the space below growing contents: the container grows with them.
@property (nonatomic, assign) BOOL consumeContainerWhitespace;
@property (nonatomic, strong) NSMutableArray<RDLVariable *> *variables;
// The report's Visual Basic as written; nil when it has none.
@property (nonatomic, copy) NSString *code;
// Written back under their element while it is still written, unless the writer now writes one of that name; `preservedNamespaces` go on the root.
@property (nonatomic, copy) NSArray<RDLPreservedNode *> *preservedNodes;
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *preservedNamespaces;
// Kept pieces are found by element path, so renames must be applied to them or the pieces drop on save.
- (void)renameKeptPiecesOfElement:(NSString *)element from:(NSString *)was to:(NSString *)name;
@property (nonatomic, readonly) RDLCodeModule *codeModule;
// Sorted; empty when it has no code.
- (NSArray<NSString *> *)codeFunctionNames;
// One line each; empty when all of it could be read or there is none.
- (NSArray<NSString *> *)codeProblems;
@property (nonatomic, assign) CGFloat width;
@property (nonatomic, strong) RDLPage *page;
@property (nonatomic, strong) RDLBand *pageHeader;
@property (nonatomic, strong) RDLBand *body;
@property (nonatomic, strong) RDLBand *pageFooter;
@property (nonatomic, strong) NSMutableArray<RDLDataSource *> *dataSources;
@property (nonatomic, strong) NSMutableArray<RDLDataSet *> *dataSets;
@property (nonatomic, strong) NSMutableArray<RDLParameter *> *parameters;
// As the file gives it, Report Builder's default when it gives none; see -placedParameterLayout.
@property (nonatomic, strong) RDLParameterLayout *parameterLayout;
@property (nonatomic, strong) NSMutableArray<RDLEmbeddedImage *> *embeddedImages;
// e.g. "Subreport 'X'".
@property (nonatomic, strong) NSMutableArray<NSString *> *warnings;
- (RDLEmbeddedImage *)embeddedImageNamed:(NSString *)name;
// Exact match, as RDL names are.
- (RDLDataSet *)dataSetNamed:(NSString *)name;
// Datasets, data regions and groups: what MS-RDL requires to be unique.
- (NSSet<NSString *> *)scopeNames;
// In a cell, a header or the corner; nil when it is in none.
- (RDLTablix *)tablixHoldingItem:(RDLItem *)item;
- (RDLDataSource *)dataSourceNamed:(NSString *)name;
- (RDLParameter *)parameterNamed:(NSString *)name;
+ (instancetype)emptyReportNamed:(NSString *)name;
// Call after adding or moving items: the bands' plain arrays have no hook.
- (void)adoptItems;
// Call after adding, removing or renaming a source: there is no hook on the arrays.
- (void)resolveDataSources;
// Render order: page header, body, page footer. Layout, hit-testing and the designer depend on it.
+ (NSArray<NSString *> *)bandKeys;
+ (BOOL)bandKeySupportsBackground:(NSString *)bandKey;
- (NSArray<RDLBand *> *)allBands;
- (RDLBand *)bandWithKey:(NSString *)key;
- (RDLItem *)itemNamed:(NSString *)name inBand:(RDLBand **)outBand;
- (NSArray<RDLItem *> *)allItems;
// Including rectangle contents and tablix cells' items.
- (NSArray<RDLItem *> *)allItemsIncludingNested;
// Row or column hierarchy, any depth, any tablix; nil when no group is called that.
- (RDLTablixMember *)tablixMemberNamed:(NSString *)name;
// A cell holds its item outside -childItems; such an item cannot be moved, and deleting it empties the cell.
- (RDLTablixCell *)cellContainingItem:(RDLItem *)item tablix:(RDLTablix **)outTablix;
@end

// A name is a letter then letters, digits and underscores, unique across the report including nested items.
@interface RDLReport (RDLNaming)
+ (BOOL)isValidName:(NSString *)name;
// Unused by any item or by anything inside `besides`; "Item" when `prefix` is empty.
- (NSString *)itemNameWithPrefix:(NSString *)prefix besides:(RDLItem *)besides;
- (BOOL)itemName:(NSString *)name isTakenBesides:(RDLItem *)item;
// Said to a person; nil when it may.
- (NSString *)whyItemName:(NSString *)name isRefusedFor:(RDLItem *)item;
// Each after its element (Textbox1, Rectangle2): what a pasted copy needs.
- (void)renameItemTreeApart:(RDLItem *)item;
@end

@interface RDLReport (RDLParameterLayout)
// The layout with every parameter, hidden ones too, in a cell: what is written and what prompts follow.
- (RDLParameterLayout *)placedParameterLayout;
@end

// Each comes back uniquely named but not added: adding is an undoable edit (RDLEditor's).
@interface RDLReport (RDLMaking)
// JSON; the provider is chosen in the pane that opens next.
- (RDLDataSource *)newDataSource;
// Reading the report's first data source, everything in it.
- (RDLDataSet *)newDataSet;
// A String asked for by its name, as Report Builder starts one.
- (RDLParameter *)newParameter;
@end

@interface RDLDataSet (RDLMaking)
// A String field reading a column of the same name.
- (RDLField *)newField;
// Starts as Nothing: with no expression it would not be calculated at all.
- (RDLField *)newCalculatedField;
@end

@interface RDLVariable (RDLMaking)
// Case ignored, as variables are looked up.
+ (RDLVariable *)newVariableBesides:(NSArray<RDLVariable *> *)others;
@end

@interface RDLReport (RDLItemLists)
// A band's or a rectangle's items; nil for what fills a tablix cell.
- (NSMutableArray<RDLItem *> *)itemListContainingItem:(RDLItem *)item;
@end

// Body items are clipped to the body band, so a straddling row is not drawn over the footer or under the header.
typedef NS_ENUM(NSInteger, RDLLaidOutRegion) {
  RDLLaidOutRegionUnspecified = 0,
  RDLLaidOutRegionPageHeader,
  RDLLaidOutRegionBody,
  RDLLaidOutRegionPageFooter,
};

@interface RDLLaidOutItem : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, assign) CGFloat x, y, w, h;
@property (nonatomic, strong) RDLStyle *style;
@property (nonatomic, assign) NSInteger zIndex;
@property (nonatomic, copy) NSString *hyperlink; // resolved URL, or nil
@property (nonatomic, assign) RDLLaidOutRegion region;
// Drawn only between pieceTop and pieceBottom, in inches from the page top.
@property (nonatomic, assign) BOOL inPiece;
@property (nonatomic, assign) CGFloat pieceTop, pieceBottom;
// Embedded bytes, or an external path or URL; all nil when there is none.
@property (nonatomic, strong) NSData *backgroundImageData;
@property (nonatomic, copy) NSString *backgroundImageMIME;
@property (nonatomic, copy) NSString *backgroundImageSrc;
@property (nonatomic, assign) RDLBackgroundRepeat backgroundRepeat;
@property (nonatomic, assign) RDLBackgroundPosition backgroundPosition;
// For diagnostics and HTML's data-kind.
@property (nonatomic, readonly) NSString *rdlElementName;
@end

// Style sparse, nil = inherit; label, tooltip and link nil for none.
@interface RDLLaidOutRun : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) RDLStyle *style;
@property (nonatomic, copy) NSString *label, *toolTip, *hyperlink;
@end

// Its runs are text.
@interface RDLLaidOutParagraph : RDLParagraphLayout
@property (nonatomic, strong) NSMutableArray<RDLLaidOutRun *> *runs;
@end

@interface RDLLaidOutTextbox : RDLLaidOutItem
@property (nonatomic, copy) NSString *text;
// Styles sparse; when nil, `text` with the item style is the whole content.
@property (nonatomic, copy) NSArray<RDLLaidOutParagraph *> *spans;
@end

@interface RDLLaidOutLine : RDLLaidOutItem
@end

@interface RDLLaidOutRectangle : RDLLaidOutItem
@end

@interface RDLLaidOutImage : RDLLaidOutItem
@property (nonatomic, copy) NSString *imageSrc;  // external URL / name
@property (nonatomic, strong) NSData *imageData; // the image's bytes, from whichever source
@property (nonatomic, copy) NSString *imageMIME;
@property (nonatomic, assign) RDLImageSizing sizing;
// In inches, at 96 dpi when it states none, as .NET reads it; 0 when not an image.
@property (nonatomic, assign) CGFloat naturalWidth, naturalHeight;
@end

@interface RDLLaidOutBarcode : RDLLaidOutItem
@property (nonatomic, strong) RDLBarcodePattern *pattern;
@property (nonatomic, assign) CGFloat dotsPerInch;  // 0 for none in particular
// In inches from the page's top left, whose dots they are snapped to.
- (NSArray<NSValue *> *)darkRects;
@end

// Size as a multiple of the chart's text; nil colour, family and Unspecified weight mean the chart's or the text's own.
@interface RDLChartTextStyle : NSObject
@property (nonatomic, assign) CGFloat scale;
@property (nonatomic, copy) NSString *color;
@property (nonatomic, assign) RDLFontWeight weight;
@property (nonatomic, assign) BOOL italic;
@property (nonatomic, copy) NSString *fontFamily;
@end

// Tick lengths are a percentage of the chart; a label interval of 0 means every step.
@class RDLChartTextStyle;

@interface RDLLaidOutChartAxis : NSObject
@property (nonatomic, assign) BOOL majorGridLines, minorGridLines;
@property (nonatomic, assign) double majorGridInterval, minorGridInterval;
@property (nonatomic, copy) NSString *majorGridColor, *minorGridColor; // nil for the chart's own
@property (nonatomic, assign) RDLChartTickMarks majorTickMarks, minorTickMarks; // None for none
@property (nonatomic, assign) double majorTickInterval, minorTickInterval;
@property (nonatomic, assign) CGFloat majorTickLength, minorTickLength;
@property (nonatomic, assign) BOOL margin;
@property (nonatomic, assign) double labelInterval;
// Format nil when it names none. The first value axis' repeat the chart's own fields.
@property (nonatomic, assign) double minimum, maximum, interval;
@property (nonatomic, copy) NSArray<NSString *> *labels;
@property (nonatomic, assign) BOOL hidden, opposite;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) RDLChartTextStyle *text, *titleText;
@property (nonatomic, assign) RDLChartAxisTitlePosition titlePosition;
@end

@interface RDLLaidOutChartSeries : NSObject
@property (nonatomic, copy) NSString *label;
@property (nonatomic, copy) NSString *color; // "#rrggbb": its Style's, else the palette's
// In category order: the data point's Color, a pie slice's palette colour, or the series'.
@property (nonatomic, copy) NSArray<NSString *> *colors;
@property (nonatomic, copy) NSArray<id> *values;
@property (nonatomic, copy) NSArray<id> *xValues; // Scatter / Bubble, else nil
// In category order; nil for other kinds or for an open or close the series does not give.
@property (nonatomic, copy) NSArray<id> *highValues, *lowValues, *startValues, *endValues;
@property (nonatomic, assign) RDLChartType type;
@property (nonatomic, assign) RDLChartSubtype subtype;
// "" for a point without one; nil when the series shows no labels.
@property (nonatomic, copy) NSArray<NSString *> *labels;
@property (nonatomic, assign) RDLChartDataLabelPosition labelPosition;
// nil colour for the chart's own; size as a multiple of the chart's text.
@property (nonatomic, copy) NSString *labelColor;
@property (nonatomic, assign) CGFloat labelScale;
@property (nonatomic, assign) BOOL labelBold;
// Size in points; nil colour for the point's own.
@property (nonatomic, assign) RDLChartMarkerType markerType;
@property (nonatomic, assign) CGFloat markerSize;
@property (nonatomic, copy) NSString *markerColor;
// nil for a non-bubble series.
@property (nonatomic, copy) NSArray<id> *sizeValues;
// 0 for the chart's first, 1 onwards for its secondaryValueAxes.
@property (nonatomic, assign) NSUInteger valueAxisIndex;
@end

@interface RDLLaidOutChart : RDLLaidOutItem
// So axis numbers are written like the rest of the report's.
@property (nonatomic, copy) NSString *language;
@property (nonatomic, copy) NSArray<NSString *> *categories;
// Outermost group first; the last is the category's own label.
@property (nonatomic, copy) NSArray<NSArray<NSString *> *> *categoryPaths;
@property (nonatomic, copy) NSArray<RDLLaidOutChartSeries *> *chartSeries;
@property (nonatomic, assign) RDLChartType chartType;
@property (nonatomic, assign) RDLChartSubtype subtype;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *categoryAxisTitle;
@property (nonatomic, copy) NSString *valueAxisTitle;
@property (nonatomic, assign) BOOL categoryAxisHidden, valueAxisHidden;
@property (nonatomic, strong) RDLLaidOutChartAxis *categoryAxis, *valueAxis;
// All scatter/bubble series with X values: a numeric category axis from xMinimum to xMaximum.
@property (nonatomic, assign) BOOL scalarCategories;
@property (nonatomic, assign) double xMinimum, xMaximum, xInterval;
@property (nonatomic, copy) NSArray<RDLLaidOutChartAxis *> *secondaryValueAxes;
// nil when the chart has data or nothing to say.
@property (nonatomic, copy) NSString *noDataMessage;
@property (nonatomic, strong) RDLChartTextStyle *noDataMessageText;
@property (nonatomic, assign) RDLChartTitlePosition noDataMessagePosition;
@property (nonatomic, copy) NSString *noDataMessageFill, *noDataMessageBorder;
@property (nonatomic, assign) BOOL legendHidden;
@property (nonatomic, assign) RDLChartLegendPosition legendPosition;
@property (nonatomic, assign) RDLChartLegendLayout legendLayout;
@property (nonatomic, assign) RDLChartTitlePosition titlePosition;
@property (nonatomic, assign) RDLChartAxisTitlePosition categoryAxisTitlePosition, valueAxisTitlePosition;
@property (nonatomic, strong) RDLChartTextStyle *legendText, *titleText;
@property (nonatomic, strong) RDLChartTextStyle *categoryAxisText, *valueAxisText;
@property (nonatomic, strong) RDLChartTextStyle *categoryAxisTitleText, *valueAxisTitleText;
// nil for none.
@property (nonatomic, copy) NSString *legendFill, *legendBorder, *titleFill, *titleBorder;
// One per step up from the minimum; nil when the axis names no Format.
@property (nonatomic, copy) NSArray<NSString *> *valueAxisLabels;
// Resolved to what should be drawn.
@property (nonatomic, assign) double axisMinimum, axisMaximum, axisInterval;
// Flattened, for a simple renderer.
@property (nonatomic, readonly) NSArray<NSNumber *> *values;
@end

@interface RDLLaidOutPage : NSObject
@property (nonatomic, assign) NSInteger index;
@property (nonatomic, assign) CGFloat width, height;
// In inches from the page top: what body items clip to.
@property (nonatomic, assign) CGFloat bodyTop, bodyBottom;
@property (nonatomic, strong) NSMutableArray<RDLLaidOutItem *> *items;
@end
