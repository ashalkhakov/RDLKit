/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLReport.h"
#import "RDLCode.h"
#import "RDLReportInternal.h"

// Lengths, styles, borders, background images, and the paragraphs and runs
// of rich text.

@implementation RDLLength

+ (instancetype)lengthWithValue:(double)value unit:(RDLLengthUnit)unit {
  RDLLength *l = [[RDLLength alloc] init];
  l->_value = value;
  l->_unit = unit == RDLLengthUnitUnspecified ? RDLLengthUnitPoint : unit;
  return l;
}

+ (instancetype)points:(double)points {
  return [self lengthWithValue:points unit:RDLLengthUnitPoint];
}

+ (instancetype)inches:(double)inches {
  return [self lengthWithValue:inches unit:RDLLengthUnitInch];
}

+ (instancetype)lengthFromString:(NSString *)string {
  NSString *t = [string stringByTrimmingCharactersInSet:
                            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if ([t length] == 0)
    return nil;
  NSString *lower = [t lowercaseString];
  RDLLengthUnit unit = RDLLengthUnitPoint;
  if ([lower hasSuffix:@"in"])
    unit = RDLLengthUnitInch;
  else if ([lower hasSuffix:@"cm"])
    unit = RDLLengthUnitCentimeter;
  else if ([lower hasSuffix:@"mm"])
    unit = RDLLengthUnitMillimeter;
  else if ([lower hasSuffix:@"pc"])
    unit = RDLLengthUnitRDL;
  return [self lengthWithValue:[t doubleValue] unit:unit];
}

static const char *RDLLengthUnitSuffix(RDLLengthUnit unit) {
  switch (unit) {
    case RDLLengthUnitInch:
      return "in";
    case RDLLengthUnitCentimeter:
      return "cm";
    case RDLLengthUnitMillimeter:
      return "mm";
    case RDLLengthUnitRDL:
      return "pc";
    default:
      return "pt";
  }
}

- (NSString *)stringValue {
  // %g so a whole number reads as "10pt" rather than "10.000000pt".
  return [NSString stringWithFormat:@"%g%s", _value, RDLLengthUnitSuffix(_unit)];
}

- (CGFloat)points {
  switch (_unit) {
    case RDLLengthUnitInch:
      return (CGFloat)(_value * RDLPointsPerInch);
    case RDLLengthUnitCentimeter:
      return (CGFloat)(_value / RDLCentimetersPerInch * RDLPointsPerInch);
    case RDLLengthUnitMillimeter:
      return (CGFloat)(_value / RDLMillimetersPerInch * RDLPointsPerInch);
    case RDLLengthUnitRDL:
      return (CGFloat)(_value * RDLPointsPerPica);
    default:
      return (CGFloat)_value;
  }
}

- (CGFloat)inches {
  return [self points] / RDLPointsPerInch;
}

- (BOOL)isEqual:(id)other {
  if (![other isKindOfClass:[RDLLength class]])
    return NO;
  RDLLength *o = other;
  return o->_unit == _unit && fabs(o->_value - _value) < 1e-9;
}

- (NSUInteger)hash {
  return (NSUInteger)(_value * 1000) ^ (NSUInteger)_unit;
}

- (NSString *)description {
  return [self stringValue];
}

@end

@implementation RDLStyleExpressions
- (BOOL)isEmpty {
  return _fontFamily == nil && _fontSize == nil && _fontWeight == nil && _fontStyle == nil &&
         _color == nil && _backgroundColor == nil && _textAlign == nil && _verticalAlign == nil &&
         _textDecoration == nil && _format == nil && _language == nil &&
         _paddingLeft == nil && _paddingRight == nil &&
         _paddingTop == nil && _paddingBottom == nil && _lineHeight == nil &&
         _writingMode == nil && _direction == nil && _backgroundGradientType == nil &&
         _backgroundGradientEndColor == nil && _textEffect == nil && _shadowColor == nil &&
         _shadowOffset == nil && _unicodeBiDi == nil && _calendar == nil && _numeralLanguage == nil &&
         _numeralVariant == nil;
}
@end

@implementation RDLBorderExpressions
- (BOOL)isEmpty {
  return _style == nil && _width == nil && _color == nil;
}
@end

@implementation RDLBorder
+ (instancetype)none {
  RDLBorder *b = [[RDLBorder alloc] init];
  b.style = RDLBorderStyleNone;
  b.width = [RDLLength points:1];
  b.color = @"#1a1916";
  return b;
}
+ (instancetype)solidColor:(NSString *)color {
  RDLBorder *b = [[RDLBorder alloc] init];
  b.style = RDLBorderStyleSolid;
  b.width = [RDLLength points:1];
  b.color = color ?: @"#1a1916";
  return b;
}
@end

@implementation RDLBackgroundImage
@end

@implementation RDLStyle

// Created on demand rather than left nil. Every reader already pairs its nil
// check with -isEmpty -- an empty holder and no holder mean the same thing --
// and an editor setting style.expressions.color through a key path cannot
// create the intermediate object itself: the write would go nowhere, silently,
// which is exactly what it did.
- (RDLStyleExpressions *)expressions {
  if (_expressions == nil)
    _expressions = [[RDLStyleExpressions alloc] init];
  return _expressions;
}

// The defaults MS-RDL gives every style property. A report that omits a
// property must render the way SSRS renders it, which is what this is for --
// and nothing may write these back into a file, or a document that said
// nothing acquires an opinion it never had.
+ (instancetype)defaultStyle {
  RDLStyle *s = [[RDLStyle alloc] init];
  s.fontFamily = @"Arial";
  s.fontSize = [RDLLength points:10];
  s.fontWeight = RDLFontWeightNormal;
  s.fontStyle = RDLFontStyleNormal;
  s.color = @"#000000";
  s.backgroundColor = @"Transparent";
  // General is not Left: numbers go right and everything else goes left, which
  // the layout decides once it knows what the text is.
  s.textAlign = RDLTextAlignGeneral;
  s.verticalAlign = RDLVerticalAlignTop;
  s.textDecoration = RDLTextDecorationNone;
  // MS-RDL 2.293.25-28 give padding no default; the RDL reference gives 0pt
  // (PaddingLeft Element (RDL), SQL Server 2005), and SSRS reads an absent one
  // as none. The 2pt in most reports is Report Builder's, written into each
  // text box it makes.
  s.paddingLeft = [RDLLength points:0];
  s.paddingRight = [RDLLength points:0];
  s.paddingTop = [RDLLength points:0];
  s.paddingBottom = [RDLLength points:0];
  // No borders, said by saying nothing about them: an unstated border draws
  // exactly as a None one does. Stating None here gave every item that never
  // mentioned a border five of them, each carrying a width and a colour, and
  // a save then wrote all of that into a file that had never said any of it.
  return s;
}

// A border with something to draw: one that is unspecified, or says None, is
// not drawn and does not hide the default underneath it.
- (RDLBorder *)borderForEdge:(RDLBoxEdge)edge {
  RDLBorder *own = nil;
  switch (edge) {
  case RDLBoxEdgeTop:
    own = _borderTop;
    break;
  case RDLBoxEdgeBottom:
    own = _borderBottom;
    break;
  case RDLBoxEdgeLeft:
    own = _borderLeft;
    break;
  case RDLBoxEdgeRight:
    own = _borderRight;
    break;
  case RDLBoxEdgeUnspecified:
    break;
  }
  // TopBorder and its siblings inherit from Border one property at a time, so
  // an edge that gives only a width keeps the default's style and colour. An
  // edge that says None draws nothing: that is a border of style None, not an
  // edge with nothing to say, and the default does not show through it.
  RDLBorderStyle style = own.style != RDLBorderStyleUnspecified ? own.style : _border.style;
  if (style == RDLBorderStyleUnspecified || style == RDLBorderStyleNone)
    return nil;
  RDLBorder *resolved = [[RDLBorder alloc] init];
  resolved.style = style;
  resolved.width = own.width ?: _border.width;
  resolved.color = [own.color length] ? own.color : _border.color;
  return resolved;
}

+ (RDLStyle *)styleByMerging:(RDLStyle *)run over:(RDLStyle *)base {
  RDLStyle *s = [[RDLStyle alloc] init];
  s.fontFamily = [run.fontFamily length] ? run.fontFamily : base.fontFamily;
  s.fontSize = run.fontSize ?: base.fontSize;
  s.fontWeight = run.fontWeight != RDLFontWeightUnspecified ? run.fontWeight : base.fontWeight;
  s.fontStyle = run.fontStyle != RDLFontStyleUnspecified ? run.fontStyle : base.fontStyle;
  s.color = [run.color length] ? run.color : base.color;
  s.backgroundColor = [run.backgroundColor length] ? run.backgroundColor : base.backgroundColor;
  s.textAlign = run.textAlign != RDLTextAlignUnspecified ? run.textAlign : base.textAlign;
  s.verticalAlign = base.verticalAlign;
  s.textDecoration =
      run.textDecoration != RDLTextDecorationUnspecified ? run.textDecoration : base.textDecoration;
  s.format = [run.format length] ? run.format : base.format;
  s.language = [run.language length] ? run.language : base.language;
  s.calendar = run.calendar != RDLCalendarUnspecified ? run.calendar : base.calendar;
  s.numeralLanguage = [run.numeralLanguage length] ? run.numeralLanguage : base.numeralLanguage;
  s.numeralVariant = run.numeralVariant > 0 ? run.numeralVariant : base.numeralVariant;
  s.paddingLeft = base.paddingLeft;
  s.paddingRight = base.paddingRight;
  s.paddingTop = base.paddingTop;
  s.paddingBottom = base.paddingBottom;
  s.lineHeight = run.lineHeight ?: base.lineHeight;
  s.direction = base.direction;
  s.writingMode = base.writingMode;
  s.backgroundGradientType = base.backgroundGradientType;
  s.backgroundGradientEndColor = base.backgroundGradientEndColor;
  s.backgroundImage = base.backgroundImage;
  s.textEffect = base.textEffect;
  s.shadowColor = base.shadowColor;
  s.shadowOffset = base.shadowOffset;
  s.unicodeBiDi = base.unicodeBiDi;
  s.border = base.border;
  s.borderLeft = base.borderLeft;
  s.borderRight = base.borderRight;
  s.borderTop = base.borderTop;
  s.borderBottom = base.borderBottom;
  return s;
}
@end

@implementation RDLTextRun
- (BOOL)hasOwnProperties {
  return self.label != nil || self.toolTip != nil || self.hyperlink != nil ||
         self.markupType == RDLMarkupTypeHTML;
}
- (void)takeOwnPropertiesFrom:(RDLTextRun *)other {
  self.label = other.label;
  self.toolTip = other.toolTip;
  self.hyperlink = other.hyperlink;
  self.markupType = other.markupType;
}
@end

@implementation RDLParagraphLayout
- (BOOL)hasOwnLayout {
  return self.leftIndent || self.rightIndent || self.hangingIndent || self.spaceBefore ||
         self.spaceAfter || self.listLevel > 0 ||
         (self.listStyle != RDLListStyleUnspecified && self.listStyle != RDLListStyleNone);
}
- (void)takeLayoutFrom:(RDLParagraphLayout *)other {
  self.leftIndent = other.leftIndent;
  self.rightIndent = other.rightIndent;
  self.hangingIndent = other.hangingIndent;
  self.spaceBefore = other.spaceBefore;
  self.spaceAfter = other.spaceAfter;
  self.listStyle = other.listStyle;
  self.listLevel = other.listLevel;
}
@end

@implementation RDLParagraph
- (instancetype)init {
  if ((self = [super init]))
    _runs = [NSMutableArray array];
  return self;
}
@end
