/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLParser.h"
#import "RDLUpgrader.h"
#import "RDLReport.h"
#import "RDLCompatibility.h"
#import <objc/runtime.h>
#import "RDLParserInternal.h"

// Writing a report out as RDL: the other half of RDLParser.m.
@implementation RDLWriter

// The writer builds an NSXMLElement tree and lets NSXMLDocument serialise it.
// It used to append to a string, which meant every value passed through a
// hand-written escaper and every tag had to be closed by hand. Escaping,
// well-formedness and attribute quoting are now the framework's problem.
//
// Serialisation is compact (no pretty-printing): RDL elements sit directly
// against each other, and inserting indentation between them would change the
// text content of mixed elements.

// A measurement, in this writer's unit. A document that came in metric goes
// out metric: the lengths mean the same either way, and an author who set the
// unit should not find it changed by a save.
- (NSString *)measurement:(CGFloat)inches {
  if (_unit == RDLReportUnitCentimeter)
    return [NSString stringWithFormat:@"%.5fcm", RDLUnitsFromInches(inches, _unit)];
  return [NSString stringWithFormat:@"%.5fin", inches];
}

static NSXMLElement *RDLEl(NSString *name) {
  return [NSXMLElement elementWithName:name];
}

static NSXMLElement *RDLElText(NSString *name, NSString *text) {
  return [NSXMLElement elementWithName:name stringValue:text ?: @""];
}

// Always writes the element, empty value included.
static void RDLAdd(NSXMLElement *parent, NSString *name, NSString *text) {
  [parent addChild:RDLElText(name, text)];
}

// Writes it only when there is something to say.
static void RDLAddIf(NSXMLElement *parent, NSString *name, NSString *text) {
  if ([text length])
    RDLAdd(parent, name, text);
}
// The mirror of RDLValueFromElement: nothing is written for a value that was never set.
static NSXMLElement *RDLDataSetReferenceElement(RDLDataSetReference *ref) {
  NSXMLElement *el = RDLEl(@"DataSetReference");
  RDLAdd(el, @"DataSetName", ref.dataSetName ?: @"");
  RDLAdd(el, @"ValueField", ref.valueField ?: @"");
  RDLAddIf(el, @"LabelField", ref.labelField);
  return el;
}

static void RDLAddAutoBoolean(NSXMLElement *parent, NSString *name, RDLAutoBoolean value) {
  if (value != RDLAutoBooleanUnspecified)
    RDLAdd(parent, name, RDLStringFromAutoBoolean(value));
}

static void RDLAddValue(NSXMLElement *parent, NSString *name, RDLValue *value) {
  if (value != nil)
    RDLAdd(parent, name, [value source]);
}

static void RDLAddAttr(NSXMLElement *el, NSString *name, NSString *value) {
  [el addAttribute:[NSXMLNode attributeWithName:name stringValue:value ?: @""]];
}

static NSXMLElement *RDLBorderElement(NSString *tag, RDLBorder *b) {
  if (b == nil)
    return nil;
  // Whatever the border states is written, and nothing it does not: an edge
  // giving only a width is a border, and saying None out loud is not the same
  // as saying nothing. Style, Width and Color used to be filled in from
  // defaults, which invented values the file never had and threw away the
  // width-only edges entirely.
  NSString *style = b.expressions.style ? [b.expressions.style source]
                    : (b.style != RDLBorderStyleUnspecified ? RDLStringFromBorderStyle(b.style) : nil);
  NSString *width = b.expressions.width ? [b.expressions.width source] : [b.width stringValue];
  NSString *color = b.expressions.color ? [b.expressions.color source]
                                        : ([b.color length] ? b.color : nil);
  if (style == nil && width == nil && color == nil)
    return nil;
  NSXMLElement *el = RDLEl(tag);
  if (style)
    RDLAdd(el, @"Style", style);
  if (width)
    RDLAdd(el, @"Width", width);
  if (color)
    RDLAdd(el, @"Color", color);
  return el;
}

// Sparse Style for rich-text runs/paragraphs: only explicitly set fields are
// written so unset ones keep inheriting from the textbox style on re-parse.
// Returns nil when nothing was set.
// A sparse style property: its expression if it has one, else its constant if
// it says anything.
static void RDLAddSparseValue(NSXMLElement *el, NSString *name, RDLExpr *expr, NSString *constant) {
  if (expr)
    RDLAdd(el, name, [expr source]);
  else if ([constant length])
    RDLAdd(el, name, constant);
}

static NSXMLElement *RDLSparseStyleElement(RDLStyle *s) {
  if (s == nil)
    return nil;
  RDLStyleExpressions *e = s.expressions;
  NSXMLElement *el = RDLEl(@"Style");
  RDLAddSparseValue(el, @"FontFamily", e.fontFamily, s.fontFamily);
  RDLAddSparseValue(el, @"FontSize", e.fontSize, [s.fontSize stringValue]);
  RDLAddSparseValue(el, @"FontWeight", e.fontWeight,
                    s.fontWeight != RDLFontWeightUnspecified ? RDLStringFromFontWeight(s.fontWeight)
                                                             : nil);
  RDLAddSparseValue(el, @"FontStyle", e.fontStyle,
                    s.fontStyle != RDLFontStyleUnspecified ? RDLStringFromFontStyle(s.fontStyle)
                                                           : nil);
  RDLAddSparseValue(el, @"Color", e.color, s.color);
  RDLAddSparseValue(el, @"BackgroundColor", e.backgroundColor, s.backgroundColor);
  RDLAddSparseValue(el, @"TextAlign", e.textAlign,
                    s.textAlign != RDLTextAlignUnspecified ? RDLStringFromTextAlign(s.textAlign)
                                                           : nil);
  RDLAddSparseValue(el, @"TextDecoration", e.textDecoration,
                    s.textDecoration != RDLTextDecorationUnspecified
                        ? RDLStringFromTextDecoration(s.textDecoration)
                        : nil);
  RDLAddSparseValue(el, @"Format", e.format, s.format);
  RDLAddSparseValue(el, @"Language", e.language, s.language);
  RDLAddSparseValue(el, @"Calendar", e.calendar,
                    s.calendar != RDLCalendarUnspecified ? RDLStringFromCalendar(s.calendar) : nil);
  RDLAddSparseValue(el, @"NumeralLanguage", e.numeralLanguage, s.numeralLanguage);
  RDLAddSparseValue(el, @"NumeralVariant", e.numeralVariant,
                    s.numeralVariant > 0 ? [NSString stringWithFormat:@"%ld", (long)s.numeralVariant] : nil);
  RDLAddSparseValue(el, @"LineHeight", e.lineHeight, [s.lineHeight stringValue]);
  NSArray *edges = @[ @[ @"Border", s.border ?: [NSNull null] ], @[ @"TopBorder", s.borderTop ?: [NSNull null] ],
                      @[ @"BottomBorder", s.borderBottom ?: [NSNull null] ],
                      @[ @"LeftBorder", s.borderLeft ?: [NSNull null] ],
                      @[ @"RightBorder", s.borderRight ?: [NSNull null] ] ];
  for (NSArray *edge in edges) {
    if (edge[1] == [NSNull null])
      continue;
    NSXMLElement *b = RDLBorderElement(edge[0], edge[1]);
    if (b)
      [el addChild:b];
  }
  return [el childCount] ? el : nil;
}

static void RDLAddSparseStyle(NSXMLElement *parent, RDLStyle *s) {
  NSXMLElement *el = RDLSparseStyleElement(s);
  if (el)
    [parent addChild:el];
}

// A property is written when it says something the spec's default does not.
// Writing them all -- which is what this did -- means a report that named no
// font comes back naming one, and stays that way: it renders in Arial under
// SSRS and in whatever this kit defaulted to ever after.
// A measurement that the spec already says by saying nothing.
static void RDLAddLengthUnlessDefault(NSXMLElement *parent, NSString *name, RDLExpr *expr,
                                       RDLLength *len, RDLLength *fallback) {
  if (expr) {
    RDLAdd(parent, name, [expr source]);
    return;
  }
  if (len == nil || [[len stringValue] isEqualToString:[fallback stringValue]])
    return;
  RDLAdd(parent, name, [len stringValue]);
}

static void RDLAddStyle(NSXMLElement *parent, RDLStyle *s) {
  if (s == nil)
    s = [RDLStyle defaultStyle];
  RDLStyle *d = [RDLStyle defaultStyle];
  NSXMLElement *el = RDLEl(@"Style");
  if (s.expressions.fontFamily)
    RDLAdd(el, @"FontFamily", [s.expressions.fontFamily source]);
  else if ([s.fontFamily length] && ![s.fontFamily isEqualToString:d.fontFamily])
    RDLAdd(el, @"FontFamily", s.fontFamily);
  if (s.expressions.fontSize)
    RDLAdd(el, @"FontSize", [s.expressions.fontSize source]);
  else if (s.fontSize && ![[s.fontSize stringValue] isEqualToString:[d.fontSize stringValue]])
    RDLAdd(el, @"FontSize", [s.fontSize stringValue]);
  if (s.expressions.fontWeight)
    RDLAdd(el, @"FontWeight", [s.expressions.fontWeight source]);
  else if (s.fontWeight != RDLFontWeightUnspecified && s.fontWeight != d.fontWeight)
    RDLAdd(el, @"FontWeight", RDLStringFromFontWeight(s.fontWeight));
  if (s.expressions.fontStyle)
    RDLAdd(el, @"FontStyle", [s.expressions.fontStyle source]);
  else if (s.fontStyle != RDLFontStyleUnspecified && s.fontStyle != RDLFontStyleNormal)
    RDLAdd(el, @"FontStyle", RDLStringFromFontStyle(s.fontStyle));
  if (s.expressions.color)
    RDLAdd(el, @"Color", [s.expressions.color source]);
  else if ([s.color length] && ![s.color isEqualToString:d.color])
    RDLAdd(el, @"Color", s.color);
  if (s.expressions.textAlign)
    RDLAdd(el, @"TextAlign", [s.expressions.textAlign source]);
  else if (s.textAlign != RDLTextAlignUnspecified && s.textAlign != d.textAlign)
    RDLAdd(el, @"TextAlign", RDLStringFromTextAlign(s.textAlign));
  if (s.expressions.verticalAlign)
    RDLAdd(el, @"VerticalAlign", [s.expressions.verticalAlign source]);
  else if (s.verticalAlign != RDLVerticalAlignUnspecified)
    RDLAdd(el, @"VerticalAlign", RDLStringFromVerticalAlign(s.verticalAlign));
  if (s.expressions.textDecoration)
    RDLAdd(el, @"TextDecoration", [s.expressions.textDecoration source]);
  else if (s.textDecoration != RDLTextDecorationUnspecified &&
           s.textDecoration != RDLTextDecorationNone)
    RDLAdd(el, @"TextDecoration", RDLStringFromTextDecoration(s.textDecoration));
  if (s.expressions.format)
    RDLAdd(el, @"Format", [s.expressions.format source]);
  else
    RDLAddIf(el, @"Format", s.format);
  if (s.expressions.language)
    RDLAdd(el, @"Language", [s.expressions.language source]);
  else
    RDLAddIf(el, @"Language", s.language);
  if (s.expressions.calendar)
    RDLAdd(el, @"Calendar", [s.expressions.calendar source]);
  else if (s.calendar != RDLCalendarUnspecified)
    RDLAdd(el, @"Calendar", RDLStringFromCalendar(s.calendar));
  if (s.expressions.numeralLanguage)
    RDLAdd(el, @"NumeralLanguage", [s.expressions.numeralLanguage source]);
  else
    RDLAddIf(el, @"NumeralLanguage", s.numeralLanguage);
  if (s.expressions.numeralVariant)
    RDLAdd(el, @"NumeralVariant", [s.expressions.numeralVariant source]);
  else if (s.numeralVariant > 0)
    RDLAdd(el, @"NumeralVariant", [NSString stringWithFormat:@"%ld", (long)s.numeralVariant]);
  if (s.expressions.backgroundColor)
    RDLAdd(el, @"BackgroundColor", [s.expressions.backgroundColor source]);
  else if (s.backgroundColor && ![s.backgroundColor isEqualToString:@"Transparent"])
    RDLAdd(el, @"BackgroundColor", s.backgroundColor);
  if (s.expressions.backgroundGradientType)
    RDLAdd(el, @"BackgroundGradientType", [s.expressions.backgroundGradientType source]);
  else if (s.backgroundGradientType != RDLGradientTypeUnspecified)
    RDLAdd(el, @"BackgroundGradientType", RDLStringFromGradientType(s.backgroundGradientType));
  if (s.expressions.backgroundGradientEndColor)
    RDLAdd(el, @"BackgroundGradientEndColor", [s.expressions.backgroundGradientEndColor source]);
  else
    RDLAddIf(el, @"BackgroundGradientEndColor", s.backgroundGradientEndColor);
  if (s.backgroundImage) {
    RDLBackgroundImage *image = s.backgroundImage;
    NSXMLElement *bi = RDLEl(@"BackgroundImage");
    RDLAdd(bi, @"Source", RDLStringFromImageSource(image.source) ?: @"External");
    RDLAdd(bi, @"Value", image.value.source ?: @"");
    RDLAddIf(bi, @"MIMEType", image.mimeType);
    if (image.repeat != RDLBackgroundRepeatUnspecified)
      RDLAdd(bi, @"BackgroundRepeat", RDLStringFromBackgroundRepeat(image.repeat));
    if (image.position != RDLBackgroundPositionUnspecified)
      RDLAdd(bi, @"Position", RDLStringFromBackgroundPosition(image.position));
    RDLAddIf(bi, @"TransparentColor", image.transparentColor);
    [el addChild:bi];
  }
  if (s.expressions.textEffect)
    RDLAdd(el, @"TextEffect", [s.expressions.textEffect source]);
  else if (s.textEffect != RDLTextEffectUnspecified)
    RDLAdd(el, @"TextEffect", RDLStringFromTextEffect(s.textEffect));
  if (s.expressions.shadowColor)
    RDLAdd(el, @"ShadowColor", [s.expressions.shadowColor source]);
  else
    RDLAddIf(el, @"ShadowColor", s.shadowColor);
  if (s.expressions.shadowOffset)
    RDLAdd(el, @"ShadowOffset", [s.expressions.shadowOffset source]);
  else if (s.shadowOffset)
    RDLAdd(el, @"ShadowOffset", [s.shadowOffset stringValue]);
  if (s.expressions.unicodeBiDi)
    RDLAdd(el, @"UnicodeBiDi", [s.expressions.unicodeBiDi source]);
  else if (s.unicodeBiDi != RDLUnicodeBiDiUnspecified)
    RDLAdd(el, @"UnicodeBiDi", RDLStringFromUnicodeBiDi(s.unicodeBiDi));
  RDLAddLengthUnlessDefault(el, @"PaddingLeft", s.expressions.paddingLeft, s.paddingLeft,
                             d.paddingLeft);
  RDLAddLengthUnlessDefault(el, @"PaddingRight", s.expressions.paddingRight, s.paddingRight,
                             d.paddingRight);
  RDLAddLengthUnlessDefault(el, @"PaddingTop", s.expressions.paddingTop, s.paddingTop,
                             d.paddingTop);
  RDLAddLengthUnlessDefault(el, @"PaddingBottom", s.expressions.paddingBottom, s.paddingBottom,
                             d.paddingBottom);
  if (s.expressions.lineHeight)
    RDLAdd(el, @"LineHeight", [s.expressions.lineHeight source]);
  else if (s.lineHeight)
    RDLAdd(el, @"LineHeight", [s.lineHeight stringValue]);
  if (s.expressions.writingMode)
    RDLAdd(el, @"WritingMode", [s.expressions.writingMode source]);
  else if (s.writingMode != RDLWritingModeUnspecified)
    RDLAdd(el, @"WritingMode", RDLStringFromWritingMode(s.writingMode));
  if (s.expressions.direction)
    RDLAdd(el, @"Direction", [s.expressions.direction source]);
  else if (s.direction != RDLLayoutDirectionUnspecified)
    RDLAdd(el, @"Direction", RDLStringFromLayoutDirection(s.direction));
  if (s.border) {
    NSXMLElement *b = RDLBorderElement(@"Border", s.border);
    if (b)
      [el addChild:b];
  }
  for (NSArray *pair in @[ @[ @"TopBorder", s.borderTop ?: [NSNull null] ],
                           @[ @"BottomBorder", s.borderBottom ?: [NSNull null] ],
                           @[ @"LeftBorder", s.borderLeft ?: [NSNull null] ],
                           @[ @"RightBorder", s.borderRight ?: [NSNull null] ] ]) {
    if (pair[1] == [NSNull null])
      continue;
    NSXMLElement *b = RDLBorderElement(pair[0], pair[1]);
    if (b)
      [el addChild:b];
  }
  [parent addChild:el];
}

- (void)addBox:(RDLItem *)it to:(NSXMLElement *)parent {
  RDLAdd(parent, @"Top", [self measurement:it.top]);
  RDLAdd(parent, @"Left", [self measurement:it.left]);
  RDLAdd(parent, @"Width", [self measurement:it.width]);
  RDLAdd(parent, @"Height", [self measurement:it.height]);
  if (it.zIndex != 0)
    RDLAdd(parent, @"ZIndex", [NSString stringWithFormat:@"%ld", (long)it.zIndex]);
}


static void RDLAddFilters(NSXMLElement *parent, NSArray<RDLFilter *> *filters) {
  if ([filters count] == 0)
    return;
  NSXMLElement *fs = RDLEl(@"Filters");
  for (RDLFilter *f in filters) {
    NSXMLElement *fe = RDLEl(@"Filter");
    RDLAddValue(fe, @"FilterExpression", f.expression);
    RDLAdd(fe, @"Operator", RDLStringFromFilterOperator(f.oper) ?: @"Equal");
    NSXMLElement *vals = RDLEl(@"FilterValues");
    for (RDLValue *v in f.values)
      RDLAddValue(vals, @"FilterValue", v);
    [fe addChild:vals];
    [fs addChild:fe];
  }
  [parent addChild:fs];
}

static void RDLAddSorts(NSXMLElement *parent, NSArray<RDLSortExpression *> *sorts) {
  if ([sorts count] == 0)
    return;
  NSXMLElement *ss = RDLEl(@"SortExpressions");
  for (RDLSortExpression *s in sorts) {
    NSXMLElement *se = RDLEl(@"SortExpression");
    RDLAddValue(se, @"Value", s.expression);
    if (s.direction != RDLSortDirectionUnspecified && s.direction != RDLSortDirectionAscending)
      RDLAdd(se, @"Direction", RDLStringFromSortDirection(s.direction));
    [ss addChild:se];
  }
  [parent addChild:ss];
}

// PageBreak holds a BreakLocation and ResetPageNumber. PageName is not one of
// its children in any schema -- it belongs to the region or the group, and is
// written there by RDLAddPageName.
static void RDLAddPageBreak(NSXMLElement *parent, RDLPageBreakLocation loc, RDLValue *disabled,
                            BOOL reset) {
  BOOL hasLocation = loc != RDLPageBreakLocationUnspecified && loc != RDLPageBreakLocationNone;
  if (!hasLocation && !reset && disabled == nil)
    return;
  NSXMLElement *pb = RDLEl(@"PageBreak");
  if (hasLocation)
    RDLAdd(pb, @"BreakLocation", RDLStringFromPageBreakLocation(loc));
  RDLAddValue(pb, @"Disabled", disabled);
  if (reset)
    RDLAdd(pb, @"ResetPageNumber", @"true");
  [parent addChild:pb];
}

static void RDLAddPageName(NSXMLElement *parent, RDLValue *pageName) {
  RDLAddValue(parent, @"PageName", pageName);
}

static void RDLAddVariables(NSXMLElement *parent, NSArray<RDLVariable *> *variables) {
  if ([variables count] == 0)
    return;
  NSXMLElement *list = RDLEl(@"Variables");
  for (RDLVariable *var in variables) {
    NSXMLElement *v = RDLEl(@"Variable");
    RDLAddAttr(v, @"Name", var.name);
    RDLAddValue(v, @"Value", var.value);
    if (var.writable)
      RDLAdd(v, @"Writable", @"true");
    [list addChild:v];
  }
  [parent addChild:list];
}

static void RDLAddVisibility(NSXMLElement *parent, RDLValue *hidden, NSString *toggleItem) {
  if (hidden == nil && [toggleItem length] == 0)
    return;
  NSXMLElement *vis = RDLEl(@"Visibility");
  if (hidden)
    RDLAddValue(vis, @"Hidden", hidden);
  RDLAddIf(vis, @"ToggleItem", toggleItem);
  [parent addChild:vis];
}

// ActionInfo holding one Hyperlink action, on an item or a text run.
static void RDLAddActionInfo(NSXMLElement *parent, RDLValue *hyperlink) {
  if (hyperlink == nil)
    return;
  NSXMLElement *info = RDLEl(@"ActionInfo");
  NSXMLElement *actions = RDLEl(@"Actions");
  NSXMLElement *action = RDLEl(@"Action");
  RDLAddValue(action, @"Hyperlink", hyperlink);
  [actions addChild:action];
  [info addChild:actions];
  [parent addChild:info];
}

static void RDLAddHyperlink(NSXMLElement *parent, RDLItem *it) {
  RDLAddActionInfo(parent, it.hyperlink);
}

static void RDLAddItemPagination(NSXMLElement *parent, RDLItem *it) {
  if (it.keepTogether)
    RDLAdd(parent, @"KeepTogether", @"true");
  RDLAddPageBreak(parent, it.pageBreak, it.pageBreakDisabled, it.resetPageNumber);
  RDLAddPageName(parent, it.pageName);
}

- (void)addMember:(RDLTablixMember *)m to:(NSXMLElement *)parent {
  NSXMLElement *me = RDLEl(@"TablixMember");
  if ([m.groupName length]) {
    NSXMLElement *group = RDLEl(@"Group");
    RDLAddAttr(group, @"Name", m.groupName);
    if ([m.groupExpressions count]) {
      NSXMLElement *ges = RDLEl(@"GroupExpressions");
      for (RDLValue *e in m.groupExpressions)
        RDLAddValue(ges, @"GroupExpression", e);
      [group addChild:ges];
    }
    if (m.parentExpression)
      RDLAddValue(group, @"Parent", m.parentExpression);
    RDLAddPageBreak(group, m.pageBreak, m.pageBreakDisabled, m.resetPageNumber);
    RDLAddPageName(group, m.pageName);
    RDLAddFilters(group, m.filters);
    RDLAddVariables(group, m.variables);
    [me addChild:group];
  }
  RDLAddSorts(me, m.sortExpressions);
  if (m.header) {
    NSXMLElement *hdr = RDLEl(@"TablixHeader");
    RDLAdd(hdr, @"Size", [self measurement:m.header.size]);
    NSXMLElement *contents = RDLEl(@"CellContents");
    if (m.header.item)
      [self addItem:m.header.item to:contents];
    [hdr addChild:contents];
    [me addChild:hdr];
  }
  if (m.repeatOnNewPage)
    RDLAdd(me, @"RepeatOnNewPage", @"true");
  if (m.fixedData)
    RDLAdd(me, @"FixedData", @"true");
  if (m.keepWithGroup != RDLKeepWithGroupUnspecified && m.keepWithGroup != RDLKeepWithGroupNone)
    RDLAdd(me, @"KeepWithGroup", RDLStringFromKeepWithGroup(m.keepWithGroup));
  if (m.keepTogether)
    RDLAdd(me, @"KeepTogether", @"true");
  if (m.hideIfNoRows)
    RDLAdd(me, @"HideIfNoRows", @"true");
  RDLAddVisibility(me, m.hidden, m.toggleItem);
  if ([m.members count]) {
    NSXMLElement *kids = RDLEl(@"TablixMembers");
    for (RDLTablixMember *c in m.members)
      [self addMember:c to:kids];
    [me addChild:kids];
  }
  [parent addChild:me];
}

// MS-RDL 2008/2010 Chart. What is written is what the reader reads back, and
// what RDLUpgrader turns an older chart into, so a 2005 report opened and
// saved comes out as a current one.
// A ChartMembers list, and the lists nested inside its members.
static NSXMLElement *RDLChartMembersElement(NSArray<RDLChartMember *> *members) {
  NSXMLElement *list = RDLEl(@"ChartMembers");
  for (RDLChartMember *m in members) {
    NSXMLElement *member = RDLEl(@"ChartMember");
    if ([m.groupExpressions count]) {
      NSXMLElement *group = RDLEl(@"Group");
      RDLAddAttr(group, @"Name", m.groupName);
      NSXMLElement *exprs = RDLEl(@"GroupExpressions");
      for (RDLValue *e in m.groupExpressions)
        RDLAddValue(exprs, @"GroupExpression", e);
      [group addChild:exprs];
      [member addChild:group];
    }
    // In the schema's order: Group, SortExpressions, ChartMembers, Label.
    RDLAddSorts(member, m.sortExpressions);
    if ([m.members count])
      [member addChild:RDLChartMembersElement(m.members)];
    RDLAddValue(member, @"Label", m.label);
    [list addChild:member];
  }
  return list;
}

static void RDLAddChartMembers(NSXMLElement *parent, NSString *hierarchyName,
                                NSArray<RDLChartMember *> *members) {
  if ([members count] == 0)
    return;
  NSXMLElement *hierarchy = RDLEl(hierarchyName);
  [hierarchy addChild:RDLChartMembersElement(members)];
  [parent addChild:hierarchy];
}

static void RDLAddChartMarker(NSXMLElement *parent, RDLChartMarker *marker) {
  if (marker == nil)
    return;
  NSXMLElement *el = RDLEl(@"ChartMarker");
  if (marker.type != RDLChartMarkerTypeUnspecified)
    RDLAdd(el, @"Type", RDLStringFromChartMarkerType(marker.type));
  RDLAddValue(el, @"Size", marker.size);
  RDLAddSparseStyle(el, marker.style);
  [parent addChild:el];
}

static void RDLAddChartDataLabel(NSXMLElement *parent, RDLChartDataLabel *label) {
  if (label == nil)
    return;
  NSXMLElement *el = RDLEl(@"ChartDataLabel");
  RDLAddSparseStyle(el, label.style);
  RDLAddValue(el, @"Label", label.label);
  if (label.useValueAsLabel)
    RDLAdd(el, @"UseValueAsLabel", @"true");
  if (label.position != RDLChartDataLabelPositionUnspecified)
    RDLAdd(el, @"Position", RDLStringFromChartDataLabelPosition(label.position));
  if (label.rotation != 0)
    RDLAdd(el, @"Rotation", [NSString stringWithFormat:@"%ld", (long)label.rotation]);
  // Visible when it is; and a hidden label that says nothing else says so,
  // since an empty label element is what this kit's older files wrote for a
  // shown one.
  if (label.visible)
    RDLAdd(el, @"Visible", @"true");
  else if ([el childCount] == 0)
    RDLAdd(el, @"Visible", @"false");
  [parent addChild:el];
}

static NSXMLElement *RDLChartAxisElement(RDLChartAxis *axis, NSString *name) {
  NSXMLElement *el = RDLEl(@"ChartAxis");
  RDLAddAttr(el, @"Name", name);
  if (axis.hidden)
    RDLAdd(el, @"Visible", @"False");
  if (axis.title != nil) {
    NSXMLElement *title = RDLEl(@"ChartAxisTitle");
    RDLAddValue(title, @"Caption", axis.title);
    if (axis.titlePosition != RDLChartAxisTitlePositionUnspecified)
      RDLAdd(title, @"Position", RDLStringFromChartAxisTitlePosition(axis.titlePosition));
    RDLAddSparseStyle(title, axis.titleStyle);
    [el addChild:title];
  }
  RDLAddSparseStyle(el, axis.style);
  NSXMLElement *grid = RDLEl(@"ChartMajorGridLines");
  RDLAdd(grid, @"Enabled", axis.showMajorGridLines ? @"True" : @"False");
  RDLAddValue(grid, @"Interval", axis.majorGridLinesInterval);
  RDLAddSparseStyle(grid, axis.majorGridLinesStyle);
  [el addChild:grid];
  if (axis.majorTickMarks != RDLChartTickMarksUnspecified || axis.majorTickMarksInterval ||
      axis.majorTickMarksLength) {
    NSXMLElement *ticks = RDLEl(@"ChartMajorTickMarks");
    if (axis.majorTickMarks != RDLChartTickMarksUnspecified)
      RDLAdd(ticks, @"Type", RDLStringFromChartTickMarks(axis.majorTickMarks));
    RDLAddValue(ticks, @"Interval", axis.majorTickMarksInterval);
    RDLAddValue(ticks, @"Length", axis.majorTickMarksLength);
    [el addChild:ticks];
  }
  if (axis.showMinorGridLines || axis.minorGridLinesInterval || axis.minorGridLinesStyle) {
    NSXMLElement *minor = RDLEl(@"ChartMinorGridLines");
    RDLAdd(minor, @"Enabled", axis.showMinorGridLines ? @"True" : @"False");
    RDLAddValue(minor, @"Interval", axis.minorGridLinesInterval);
    RDLAddSparseStyle(minor, axis.minorGridLinesStyle);
    [el addChild:minor];
  }
  BOOL minorTicks = axis.minorTickMarks != RDLChartTickMarksUnspecified && axis.minorTickMarks != RDLChartTickMarksNone;
  if (minorTicks || axis.minorTickMarksInterval || axis.minorTickMarksLength) {
    NSXMLElement *minor = RDLEl(@"ChartMinorTickMarks");
    RDLAdd(minor, @"Enabled", minorTicks ? @"True" : @"False");
    if (minorTicks)
      RDLAdd(minor, @"Type", RDLStringFromChartTickMarks(axis.minorTickMarks));
    RDLAddValue(minor, @"Interval", axis.minorTickMarksInterval);
    RDLAddValue(minor, @"Length", axis.minorTickMarksLength);
    [el addChild:minor];
  }
  if (axis.margin != RDLChartAxisMarginUnspecified)
    RDLAdd(el, @"Margin", RDLStringFromChartAxisMargin(axis.margin));
  RDLAddValue(el, @"LabelInterval", axis.labelInterval);
  RDLAddValue(el, @"Minimum", axis.minimum);
  RDLAddValue(el, @"Maximum", axis.maximum);
  RDLAddValue(el, @"Interval", axis.majorInterval);
  if (axis.scalar)
    RDLAdd(el, @"Scalar", @"true");
  if (axis.location != RDLChartAxisLocationUnspecified)
    RDLAdd(el, @"Location", RDLStringFromChartAxisLocation(axis.location));
  return el;
}

// An axis collection. ChartAxis@Name is required, so an axis without a name is
// written as Report Builder names them: Primary, then Secondary.
static void RDLAddChartAxes(NSXMLElement *parent, NSString *collectionName, NSArray<RDLChartAxis *> *axes) {
  NSXMLElement *collection = RDLEl(collectionName);
  for (NSUInteger i = 0; i < [axes count]; i++) {
    NSString *fallback = i == 0 ? @"Primary"
                         : i == 1 ? @"Secondary"
                                  : [NSString stringWithFormat:@"Secondary%lu", (unsigned long)i];
    [collection addChild:RDLChartAxisElement(axes[i], axes[i].name ?: fallback)];
  }
  [parent addChild:collection];
}

- (void)addChart:(RDLChart *)chart to:(NSXMLElement *)parent {
  NSXMLElement *el = RDLEl(@"Chart");
  RDLAddAttr(el, @"Name", chart.name);
  [self addBox:chart to:el];
  RDLAddVisibility(el, chart.hidden, chart.toggleItem);
  RDLAddItemPagination(el, chart);
  RDLAddStyle(el, chart.style);
  RDLAddIf(el, @"DataSetName", chart.dataSetName);
  RDLAddFilters(el, chart.filters);
  RDLAddSorts(el, chart.sortExpressions);
  RDLAddChartMembers(el, @"ChartCategoryHierarchy", chart.categoryMembers);
  RDLAddChartMembers(el, @"ChartSeriesHierarchy", chart.seriesMembers);

  NSXMLElement *data = RDLEl(@"ChartData");
  NSXMLElement *collection = RDLEl(@"ChartSeriesCollection");
  for (RDLChartSeries *series in chart.series) {
    NSXMLElement *se = RDLEl(@"ChartSeries");
    RDLAddAttr(se, @"Name", series.name);
    NSXMLElement *points = RDLEl(@"ChartDataPoints");
    NSXMLElement *point = RDLEl(@"ChartDataPoint");
    NSXMLElement *values = RDLEl(@"ChartDataPointValues");
    RDLAddValue(values, @"X", series.x);
    RDLAddValue(values, @"Y", series.value);
    RDLAddValue(values, @"Size", series.size);
    RDLAddValue(values, @"High", series.high);
    RDLAddValue(values, @"Low", series.low);
    RDLAddValue(values, @"Start", series.start);
    RDLAddValue(values, @"End", series.end);
    [point addChild:values];
    RDLAddChartDataLabel(point, series.dataLabel);
    RDLAddSparseStyle(point, series.pointStyle);
    RDLAddChartMarker(point, series.marker);
    [points addChild:point];
    [se addChild:points];
    RDLAddChartDataLabel(se, series.seriesDataLabel);
    RDLAddChartMarker(se, series.seriesMarker);
    RDLAddSparseStyle(se, series.style);
    RDLAddIf(se, @"ValueAxisName", series.valueAxisName);
    // The type lives on the series from 2008 onwards; fall back to the
    // chart's own so a designer-made chart still says what it is.
    NSString *typeName = nil, *subtypeName = nil;
    RDLChartKindToRDL([chart typeOfSeries:series], [chart subtypeOfSeries:series], &typeName, &subtypeName);
    RDLAdd(se, @"Type", typeName);
    RDLAddIf(se, @"Subtype", subtypeName);
    [collection addChild:se];
  }
  [data addChild:collection];
  [el addChild:data];

  NSXMLElement *areas = RDLEl(@"ChartAreas");
  NSXMLElement *area = RDLEl(@"ChartArea");
  RDLAddChartAxes(area, @"ChartCategoryAxes", @[ chart.categoryAxis ]);
  RDLAddChartAxes(area, @"ChartValueAxes", [@[ chart.valueAxis ] arrayByAddingObjectsFromArray:chart.secondaryValueAxes]);
  [areas addChild:area];
  [el addChild:areas];

  NSXMLElement *legends = RDLEl(@"ChartLegends");
  NSXMLElement *legend = RDLEl(@"ChartLegend");
  if (chart.legendHidden)
    RDLAdd(legend, @"Hidden", @"true");
  if (chart.legendPosition != RDLChartLegendPositionUnspecified)
    RDLAdd(legend, @"Position", RDLStringFromChartLegendPosition(chart.legendPosition));
  if (chart.legendLayout != RDLChartLegendLayoutUnspecified)
    RDLAdd(legend, @"Layout", RDLStringFromChartLegendLayout(chart.legendLayout));
  RDLAddSparseStyle(legend, chart.legendStyle);
  [legends addChild:legend];
  [el addChild:legends];

  if (chart.chartTitle != nil) {
    NSXMLElement *titles = RDLEl(@"ChartTitles");
    NSXMLElement *title = RDLEl(@"ChartTitle");
    RDLAddValue(title, @"Caption", chart.chartTitle);
    if (chart.titlePosition != RDLChartTitlePositionUnspecified)
      RDLAdd(title, @"Position", RDLStringFromChartTitlePosition(chart.titlePosition));
    RDLAddSparseStyle(title, chart.titleStyle);
    [titles addChild:title];
    [el addChild:titles];
  }
  if (chart.noDataMessage != nil) {
    NSXMLElement *noData = RDLEl(@"ChartNoDataMessage");
    RDLAddAttr(noData, @"Name", @"NoDataMessage");
    RDLAddValue(noData, @"Caption", chart.noDataMessage);
    if (chart.noDataMessagePosition != RDLChartTitlePositionUnspecified)
      RDLAdd(noData, @"Position", RDLStringFromChartTitlePosition(chart.noDataMessagePosition));
    if (chart.noDataMessageHidden)
      RDLAdd(noData, @"Hidden", @"true");
    RDLAddSparseStyle(noData, chart.noDataMessageStyle);
    [el addChild:noData];
  }
  if (chart.palette != RDLChartPaletteUnspecified)
    RDLAdd(el, @"Palette", RDLStringFromChartPalette(chart.palette));
  if ([chart.customPaletteColors count]) {
    NSXMLElement *colors = RDLEl(@"ChartCustomPaletteColors");
    for (RDLValue *color in chart.customPaletteColors)
      RDLAddValue(colors, @"ChartCustomPaletteColor", color);
    [el addChild:colors];
  }
  [parent addChild:el];
}

- (void)addTablix:(RDLTablix *)it to:(NSXMLElement *)parent {
  if (it.tablixBody == nil || [it.tablixBody.rows count] == 0)
    [it rebuildTablix];
  NSXMLElement *tx = RDLEl(@"Tablix");
  RDLAddAttr(tx, @"Name", it.name);
  [self addBox:it to:tx];
  RDLAdd(tx, @"DataSetName", it.dataSetName);
  RDLAddIf(tx, @"NoRowsMessage", it.noRowsMessage);
  if (it.layoutDirection != RDLLayoutDirectionUnspecified)
    RDLAdd(tx, @"LayoutDirection", RDLStringFromLayoutDirection(it.layoutDirection));
  if (it.groupsBeforeRowHeaders > 0)
    RDLAdd(tx, @"GroupsBeforeRowHeaders",
           [NSString stringWithFormat:@"%ld", (long)it.groupsBeforeRowHeaders]);
  if (it.repeatColumnHeaders)
    RDLAdd(tx, @"RepeatColumnHeaders", @"true");
  if (it.repeatRowHeaders)
    RDLAdd(tx, @"RepeatRowHeaders", @"true");
  if (it.fixedColumnHeaders)
    RDLAdd(tx, @"FixedColumnHeaders", @"true");
  if (it.fixedRowHeaders)
    RDLAdd(tx, @"FixedRowHeaders", @"true");
  if (it.omitBorderOnPageBreak)
    RDLAdd(tx, @"OmitBorderOnPageBreak", @"true");
  if (it.keepTogether)
    RDLAdd(tx, @"KeepTogether", @"true");
  RDLAddPageBreak(tx, it.pageBreak, it.pageBreakDisabled, it.resetPageNumber);
  RDLAddPageName(tx, it.pageName);
  RDLAddFilters(tx, it.filters);
  RDLAddSorts(tx, it.sortExpressions);
  RDLAddStyle(tx, it.style);
  if ([it.cornerRows count]) {
    NSXMLElement *corner = RDLEl(@"TablixCorner");
    NSXMLElement *rows = RDLEl(@"TablixCornerRows");
    for (NSArray *crow in it.cornerRows) {
      NSXMLElement *row = RDLEl(@"TablixCornerRow");
      for (RDLTablixCell *cell in crow) {
        NSXMLElement *cc = RDLEl(@"TablixCornerCell");
        NSXMLElement *contents = RDLEl(@"CellContents");
        if (cell.item)
          [self addItem:cell.item to:contents];
        [cc addChild:contents];
        [row addChild:cc];
      }
      [rows addChild:row];
    }
    [corner addChild:rows];
    [tx addChild:corner];
  }
  NSXMLElement *body = RDLEl(@"TablixBody");
  NSXMLElement *cols = RDLEl(@"TablixColumns");
  for (RDLTablixColumn *c in it.tablixBody.columns) {
    NSXMLElement *col = RDLEl(@"TablixColumn");
    RDLAdd(col, @"Width", [self measurement:c.width]);
    [cols addChild:col];
  }
  [body addChild:cols];
  NSXMLElement *rows = RDLEl(@"TablixRows");
  for (RDLTablixRow *row in it.tablixBody.rows) {
    NSXMLElement *re = RDLEl(@"TablixRow");
    RDLAdd(re, @"Height", [self measurement:row.height]);
    NSXMLElement *cells = RDLEl(@"TablixCells");
    for (RDLTablixCell *cell in row.cells) {
      NSXMLElement *ce = RDLEl(@"TablixCell");
      NSXMLElement *contents = RDLEl(@"CellContents");
      if (cell.item)
        [self addItem:cell.item to:contents];
      if (cell.colSpan > 1)
        RDLAdd(contents, @"ColSpan", [NSString stringWithFormat:@"%ld", (long)cell.colSpan]);
      if (cell.rowSpan > 1)
        RDLAdd(contents, @"RowSpan", [NSString stringWithFormat:@"%ld", (long)cell.rowSpan]);
      [ce addChild:contents];
      [cells addChild:ce];
    }
    [re addChild:cells];
    [rows addChild:re];
  }
  [body addChild:rows];
  [tx addChild:body];

  NSXMLElement *colH = RDLEl(@"TablixColumnHierarchy");
  NSXMLElement *colMembers = RDLEl(@"TablixMembers");
  if ([it.columnHierarchy.members count]) {
    for (RDLTablixMember *m in it.columnHierarchy.members)
      [self addMember:m to:colMembers];
  } else {
    for (NSUInteger i = 0; i < [it.tablixBody.columns count]; i++)
      [colMembers addChild:RDLEl(@"TablixMember")];
  }
  [colH addChild:colMembers];
  [tx addChild:colH];

  NSXMLElement *rowH = RDLEl(@"TablixRowHierarchy");
  NSXMLElement *rowMembers = RDLEl(@"TablixMembers");
  if ([it.rowHierarchy.members count]) {
    for (RDLTablixMember *m in it.rowHierarchy.members)
      [self addMember:m to:rowMembers];
  } else {
    NSXMLElement *hdr = RDLEl(@"TablixMember");
    RDLAdd(hdr, @"RepeatOnNewPage", @"true");
    RDLAdd(hdr, @"KeepWithGroup", @"After");
    [rowMembers addChild:hdr];
    NSXMLElement *details = RDLEl(@"TablixMember");
    NSXMLElement *group = RDLEl(@"Group");
    RDLAddAttr(group, @"Name",
                [NSString stringWithFormat:@"%@_Details", it.name ?: @"Tablix"]);
    [details addChild:group];
    [rowMembers addChild:details];
  }
  [rowH addChild:rowMembers];
  [tx addChild:rowH];
  [parent addChild:tx];
}

// Written back as it was read: this kit cannot describe a gauge or a map, so
// the only way not to lose one is not to rewrite it. The box and the name are
// refreshed from the model, so a placeholder moved on the canvas stays where
// it was put. If the kept element cannot be read back -- a prefix whose
// declaration lived further up the original document -- the item is written
// with its name and box, which is what is left of it.
- (void)addUnsupportedItem:(RDLUnsupportedItem *)it to:(NSXMLElement *)parent {
  NSXMLElement *el = [it.sourceXML length]
                         ? [[NSXMLElement alloc] initWithXMLString:it.sourceXML error:NULL]
                         : nil;
  if (el == nil)
    el = RDLEl(it.rdlElementName);
  for (NSXMLNode *n in [[el children] copy])
    if (n.kind == NSXMLElementKind &&
        [@[ @"Top", @"Left", @"Height", @"Width", @"ZIndex" ] containsObject:[n localName]])
      [n detach];
  NSXMLNode *nameAttr = [el attributeForName:@"Name"];
  if (nameAttr)
    [nameAttr setStringValue:it.name ?: @""];
  else
    RDLAddAttr(el, @"Name", it.name);
  [self addBox:it to:el];
  [parent addChild:el];
}

- (void)addItem:(RDLItem *)it to:(NSXMLElement *)parent {
  if ([it isKindOfClass:[RDLUnsupportedItem class]]) {
    [self addUnsupportedItem:(RDLUnsupportedItem *)it to:parent];
    return;
  }
  if ([it isKindOfClass:[RDLLine class]]) {
    NSXMLElement *el = RDLEl(@"Line");
    RDLAddAttr(el, @"Name", it.name);
    [self addBox:it to:el];
    RDLAddVisibility(el, it.hidden, it.toggleItem);
    RDLAddItemPagination(el, it);
    RDLAddStyle(el, it.style);
    [parent addChild:el];
    return;
  }
  if ([it isKindOfClass:[RDLImage class]]) {
    RDLImage *img = (RDLImage *)it;
    NSXMLElement *el = RDLEl(@"Image");
    RDLAddAttr(el, @"Name", it.name);
    [self addBox:it to:el];
    RDLAddVisibility(el, it.hidden, it.toggleItem);
    RDLAddItemPagination(el, it);
    RDLAddHyperlink(el, it);
    RDLAdd(el, @"Source", RDLStringFromImageSource(img.source) ?: @"External");
    RDLAdd(el, @"Value", img.value.source ?: @"");
    RDLAddIf(el, @"MIMEType", img.mimeType);
    if (img.sizing != RDLImageSizingUnspecified && img.sizing != RDLImageSizingAutoSize)
      RDLAdd(el, @"Sizing", RDLStringFromImageSizing(img.sizing));
    RDLAddStyle(el, it.style);
    [parent addChild:el];
    return;
  }
  if ([it isKindOfClass:[RDLRectangle class]]) {
    NSXMLElement *el = RDLEl(@"Rectangle");
    RDLAddAttr(el, @"Name", it.name);
    [self addBox:it to:el];
    RDLAddVisibility(el, it.hidden, it.toggleItem);
    RDLAddItemPagination(el, it);
    RDLAddStyle(el, it.style);
    if ([it.childItems count]) {
      NSXMLElement *kids = RDLEl(@"ReportItems");
      for (RDLItem *c in it.childItems)
        [self addItem:c to:kids];
      [el addChild:kids];
    }
    [parent addChild:el];
    return;
  }
  if ([it isKindOfClass:[RDLSubreport class]]) {
    RDLSubreport *sub = (RDLSubreport *)it;
    NSXMLElement *el = RDLEl(@"Subreport");
    RDLAddAttr(el, @"Name", it.name);
    [self addBox:it to:el];
    RDLAddVisibility(el, it.hidden, it.toggleItem);
    RDLAddItemPagination(el, it);
    RDLAdd(el, @"ReportName", sub.reportName ?: @"");
    if ([sub.parameters count]) {
      NSXMLElement *ps = RDLEl(@"Parameters");
      for (RDLSubreportParameter *sp in sub.parameters) {
        NSXMLElement *pe = RDLEl(@"Parameter");
        RDLAddAttr(pe, @"Name", sp.name);
        RDLAddValue(pe, @"Value", sp.value);
        RDLAddValue(pe, @"Omit", sp.omit);
        [ps addChild:pe];
      }
      [el addChild:ps];
    }
    RDLAddIf(el, @"NoRowsMessage", sub.noRowsMessage);
    if (sub.mergeTransactions)
      RDLAdd(el, @"MergeTransactions", @"true");
    if (sub.omitBorderOnPageBreak)
      RDLAdd(el, @"OmitBorderOnPageBreak", @"true");
    RDLAddStyle(el, it.style);
    [parent addChild:el];
    return;
  }
  if ([it isKindOfClass:[RDLChart class]]) {
    [self addChart:(RDLChart *)it to:parent];
    return;
  }
  if ([it isKindOfClass:[RDLTablix class]]) {
    [self addTablix:(RDLTablix *)it to:parent];
    return;
  }

  RDLTextbox *tb = (RDLTextbox *)it;
  NSXMLElement *el = RDLEl(@"Textbox");
  RDLAddAttr(el, @"Name", it.name);
  [self addBox:it to:el];
  RDLAddVisibility(el, it.hidden, it.toggleItem);
  RDLAddHyperlink(el, it);
  RDLAddItemPagination(el, it);
  if (tb.canGrow)
    RDLAdd(el, @"CanGrow", @"true");
  if (tb.canShrink)
    RDLAdd(el, @"CanShrink", @"true");
  RDLAddIf(el, @"HideDuplicates", tb.hideDuplicates);
  RDLAddStyle(el, it.style);
  NSXMLElement *paras = RDLEl(@"Paragraphs");
  if ([tb.paragraphs count]) {
    for (RDLParagraph *para in tb.paragraphs) {
      NSXMLElement *pe = RDLEl(@"Paragraph");
      RDLAddSparseStyle(pe, para.style);
      for (NSArray *pair in @[ @[ @"LeftIndent", para.leftIndent ?: [NSNull null] ],
                               @[ @"RightIndent", para.rightIndent ?: [NSNull null] ],
                               @[ @"HangingIndent", para.hangingIndent ?: [NSNull null] ],
                               @[ @"SpaceBefore", para.spaceBefore ?: [NSNull null] ],
                               @[ @"SpaceAfter", para.spaceAfter ?: [NSNull null] ] ])
        if (pair[1] != [NSNull null])
          RDLAdd(pe, pair[0], [(RDLLength *)pair[1] stringValue]);
      if (para.listStyle != RDLListStyleUnspecified)
        RDLAdd(pe, @"ListStyle", RDLStringFromListStyle(para.listStyle));
      if (para.listLevel > 0)
        RDLAdd(pe, @"ListLevel", [NSString stringWithFormat:@"%ld", (long)para.listLevel]);
      NSXMLElement *runs = RDLEl(@"TextRuns");
      for (RDLTextRun *run in para.runs) {
        NSXMLElement *re = RDLEl(@"TextRun");
        RDLAddValue(re, @"Label", run.label);
        RDLAdd(re, @"Value", run.value.source ?: @"");
        RDLAddActionInfo(re, run.hyperlink);
        RDLAddValue(re, @"ToolTip", run.toolTip);
        if (run.markupType != RDLMarkupTypeUnspecified)
          RDLAdd(re, @"MarkupType", RDLStringFromMarkupType(run.markupType));
        RDLAddSparseStyle(re, run.style);
        [runs addChild:re];
      }
      [pe addChild:runs];
      [paras addChild:pe];
    }
  } else {
    NSXMLElement *pe = RDLEl(@"Paragraph");
    NSXMLElement *runs = RDLEl(@"TextRuns");
    NSXMLElement *re = RDLEl(@"TextRun");
    RDLAdd(re, @"Value", tb.value.source ?: @"");
    RDLAddStyle(re, it.style);
    [runs addChild:re];
    [pe addChild:runs];
    [paras addChild:pe];
  }
  [el addChild:paras];
  [parent addChild:el];
}

// What a Body and a PageSection have in common: a height, a style and the
// items. Everything a body may carry, and nothing it may not.
- (void)addBandItems:(RDLBand *)b to:(NSXMLElement *)parent {
  RDLAdd(parent, @"Height", [self measurement:b.height]);
  if (b.style)
    RDLAddStyle(parent, b.style);
  NSXMLElement *items = RDLEl(@"ReportItems");
  for (RDLItem *it in b.items)
    [self addItem:it to:items];
  [parent addChild:items];
}

- (void)addBand:(RDLBand *)b to:(NSXMLElement *)parent {
  [self addBandItems:b to:parent];
  if (b.printOnFirstPage)
    RDLAdd(parent, @"PrintOnFirstPage", @"true");
  if (b.printOnLastPage)
    RDLAdd(parent, @"PrintOnLastPage", @"true");
}

- (instancetype)initWithUnit:(RDLReportUnit)unit {
  if ((self = [super init]))
    _unit = unit != RDLReportUnitUnspecified ? unit : RDLReportUnitInch;
  return self;
}

- (instancetype)init {
  return [self initWithUnit:RDLReportUnitInch];
}

+ (NSString *)XMLStringFromReport:(RDLReport *)report {
  return [[[self alloc] initWithUnit:report.unit] XMLStringFromReport:report];
}

// The Report element as this kit writes the report, before anything kept from
// the file it was read from goes back in.
- (NSXMLElement *)rootForReport:(RDLReport *)report {
  NSXMLElement *root = RDLEl(@"Report");
  // Written as plain attributes rather than through -addNamespace:. Cocoa reads
  // +namespaceWithName:@"" as the default namespace; GNUstep copies the prefix
  // as given, and the document it then writes does not read back -- the root
  // arrives unrecognisable and every round trip fails at "Root element must be
  // Report". An xmlns attribute means the same thing to both.
  RDLAddAttr(root, @"xmlns",
              @"http://schemas.microsoft.com/sqlserver/reporting/2010/01/reportdefinition");
  RDLAddAttr(root, @"xmlns:rd",
              @"http://schemas.microsoft.com/SQLServer/reporting/reportdesigner");
  RDLAdd(root, @"rd:ReportUnitType", RDLStringFromReportUnit(report.unit));
  // The 2010 Report has no Name child. The name is this kit's own, so it goes
  // in the designer namespace the schema leaves open (xsd:any ##other), where
  // it validates and still round-trips: the reader matches local names, the
  // way it already does for rd:ReportUnitType.
  RDLAdd(root, @"rd:ReportName", report.name);
  RDLAdd(root, @"Description", report.reportDescription);
  RDLAdd(root, @"Author", report.author);
  RDLAddValue(root, @"Language", report.language);
  RDLAddValue(root, @"InitialPageName", report.initialPageName);
  if (report.consumeContainerWhitespace)
    RDLAdd(root, @"ConsumeContainerWhitespace", @"true");
  RDLAddVariables(root, report.variables);
  RDLAddIf(root, @"Code", report.code);

  // The sources the report has, and no others. A "Demo" source used to be
  // invented for a report that declared none, which wrote a data source nobody
  // had asked for and hid the real problem: a dataset with nowhere to read
  // from.
  if ([report.dataSources count]) {
    NSXMLElement *sources = RDLEl(@"DataSources");
    for (RDLDataSource *src in report.dataSources) {
      NSXMLElement *se = RDLEl(@"DataSource");
      RDLAddAttr(se, @"Name", src.name);
      NSXMLElement *conn = RDLEl(@"ConnectionProperties");
      RDLAdd(conn, @"DataProvider", src.dataProvider ?: @"JSON");
      RDLAdd(conn, @"ConnectString", src.connectString);
      [se addChild:conn];
      [sources addChild:se];
    }
    [root addChild:sources];
  }

  NSXMLElement *sets = RDLEl(@"DataSets");
  for (RDLDataSet *ds in report.dataSets) {
    // CommandText is the query and nothing else: MS-RDL calls it "the query to
    // execute to obtain data for a DataSet", and a data provider is what
    // executes it. The data itself belongs to the data source -- a document it
    // names, or one carried in its connect string -- so rows are never written
    // here. They used to be, for a dataset someone had typed rows into with no
    // source behind it; a dataset now names a source, the way Report Builder
    // requires, and rows bound at run time stay at run time.
    NSString *cmd = ds.commandText;
    NSXMLElement *de = RDLEl(@"DataSet");
    RDLAddAttr(de, @"Name", ds.name);
    NSXMLElement *query = RDLEl(@"Query");
    // As it stands, empty included: a dataset that names no source is a fault
    // the checker reports, and inventing a name here would hide it in the file
    // and point the reader at a source that does not exist.
    RDLAdd(query, @"DataSourceName", ds.dataSourceName);
    RDLAdd(query, @"CommandText", cmd);
    if (ds.commandType != RDLCommandTypeUnspecified)
      RDLAdd(query, @"CommandType", RDLStringFromCommandType(ds.commandType));
    if ([ds.queryParameters count]) {
      NSXMLElement *queryParameters = RDLEl(@"QueryParameters");
      for (RDLQueryParameter *qp in ds.queryParameters) {
        NSXMLElement *qe = RDLEl(@"QueryParameter");
        RDLAddAttr(qe, @"Name", qp.name);
        RDLAddValue(qe, @"Value", qp.value ?: [RDLValue literal:@""]);
        NSXMLElement *valueEl = [[qe elementsForName:@"Value"] lastObject];
        if (valueEl && qp.dataType != RDLParameterDataTypeUnspecified)
          RDLAddAttr(valueEl, @"DataType", RDLStringFromParameterDataType(qp.dataType));
        [queryParameters addChild:qe];
      }
      [query addChild:queryParameters];
    }
    if (ds.timeout > 0)
      RDLAdd(query, @"Timeout", [NSString stringWithFormat:@"%ld", (long)ds.timeout]);
    [de addChild:query];
    NSXMLElement *fields = RDLEl(@"Fields");
    for (RDLField *fld in ds.fields) {
      NSXMLElement *fe = RDLEl(@"Field");
      RDLAddAttr(fe, @"Name", fld.name);
      // A calculated field carries an expression instead of a source column.
      if ([fld isCalculated])
        RDLAddValue(fe, @"Value", fld.value);
      else
        RDLAdd(fe, @"DataField", [fld.dataField length] ? fld.dataField : fld.name);
      // FieldType has no TypeName of its own: the field's data type is the
      // designer's note about it, and every real file writes it prefixed. The
      // reader matches local names, so this is read back either way.
      if (fld.dataType != RDLFieldDataTypeUnknown)
        RDLAdd(fe, @"rd:TypeName", RDLStringFromFieldDataType(fld.dataType));
      [fields addChild:fe];
    }
    [de addChild:fields];
    RDLAddFilters(de, ds.filters);
    RDLAddAutoBoolean(de, @"CaseSensitivity", ds.caseSensitivity);
    RDLAddAutoBoolean(de, @"AccentSensitivity", ds.accentSensitivity);
    RDLAddAutoBoolean(de, @"KanatypeSensitivity", ds.kanatypeSensitivity);
    RDLAddAutoBoolean(de, @"WidthSensitivity", ds.widthSensitivity);
    RDLAddAutoBoolean(de, @"InterpretSubtotalsAsDetails", ds.interpretSubtotalsAsDetails);
    RDLAddIf(de, @"Collation", ds.collation);
    [sets addChild:de];
  }
  [root addChild:sets];

  NSXMLElement *params = RDLEl(@"ReportParameters");
  for (RDLParameter *p in report.parameters) {
    NSXMLElement *pe = RDLEl(@"ReportParameter");
    RDLAddAttr(pe, @"Name", p.name);
    RDLAdd(pe, @"DataType", RDLStringFromParameterDataType(p.dataType) ?: @"String");
    if (p.prompt)
      RDLAdd(pe, @"Prompt", p.prompt);
    if (p.nullable)
      RDLAdd(pe, @"Nullable", @"true");
    if (p.allowBlank)
      RDLAdd(pe, @"AllowBlank", @"true");
    if (p.multiValue)
      RDLAdd(pe, @"MultiValue", @"true");
    if (p.hidden)
      RDLAdd(pe, @"Hidden", @"true");
    if (p.usedInQuery != RDLUsedInQueryUnspecified)
      RDLAdd(pe, @"UsedInQuery", RDLStringFromUsedInQuery(p.usedInQuery));
    NSArray<RDLValue *> *defaults = p.defaultValues;
    // A DefaultValue holds its values or where to read them, never neither.
    if (p.defaultValuesReference) {
      NSXMLElement *def = RDLEl(@"DefaultValue");
      [def addChild:RDLDataSetReferenceElement(p.defaultValuesReference)];
      [pe addChild:def];
    } else if ([defaults count]) {
      NSXMLElement *def = RDLEl(@"DefaultValue");
      NSXMLElement *values = RDLEl(@"Values");
      for (RDLValue *v in defaults)
        RDLAddValue(values, @"Value", v);
      [def addChild:values];
      [pe addChild:def];
    }
    if (p.validValuesReference) {
      NSXMLElement *valid = RDLEl(@"ValidValues");
      [valid addChild:RDLDataSetReferenceElement(p.validValuesReference)];
      [pe addChild:valid];
    } else if ([p.validValues count]) {
      NSXMLElement *valid = RDLEl(@"ValidValues");
      NSXMLElement *pvs = RDLEl(@"ParameterValues");
      for (RDLValue *v in p.validValues) {
        NSXMLElement *pv = RDLEl(@"ParameterValue");
        RDLAddValue(pv, @"Value", v);
        RDLAddValue(pv, @"Label", [p labelForValidValue:[v source]]);
        [pvs addChild:pv];
      }
      [valid addChild:pvs];
      [pe addChild:valid];
    }
    [params addChild:pe];
  }
  [root addChild:params];

  if ([report.embeddedImages count]) {
    NSXMLElement *imgs = RDLEl(@"EmbeddedImages");
    for (RDLEmbeddedImage *img in report.embeddedImages) {
      NSXMLElement *ie = RDLEl(@"EmbeddedImage");
      RDLAddAttr(ie, @"Name", img.name);
      RDLAdd(ie, @"MIMEType", img.mimeType ?: @"image/png");
      RDLAdd(ie, @"ImageData", [img.imageData base64EncodedStringWithOptions:0] ?: @"");
      [imgs addChild:ie];
    }
    [root addChild:imgs];
  }

  // Body, Width and Page belong to a ReportSection in 2010 and 2016. Written
  // at the root -- which is what this wrote while declaring the 2010
  // namespace -- Report Builder rejects the file: "The element 'Report' has
  // invalid child element 'Body'".
  NSXMLElement *sections = RDLEl(@"ReportSections");
  NSXMLElement *section = RDLEl(@"ReportSection");
  [sections addChild:section];
  [root addChild:sections];

  NSXMLElement *body = RDLEl(@"Body");
  // A band's PrintOnFirstPage/PrintOnLastPage belong to a PageSection. BodyType
  // has no such children, so the body gets the band writer without them.
  [self addBandItems:report.body to:body];
  [section addChild:body];

  RDLAdd(section, @"Width", [self measurement:report.width]);

  NSXMLElement *page = RDLEl(@"Page");
  RDLAdd(page, @"PageHeight", [self measurement:report.page.pageHeight]);
  RDLAdd(page, @"PageWidth", [self measurement:report.page.pageWidth]);
  RDLAdd(page, @"LeftMargin", [self measurement:report.page.leftMargin]);
  RDLAdd(page, @"RightMargin", [self measurement:report.page.rightMargin]);
  RDLAdd(page, @"TopMargin", [self measurement:report.page.topMargin]);
  RDLAdd(page, @"BottomMargin", [self measurement:report.page.bottomMargin]);
  if (report.page.columns > 1)
    RDLAdd(page, @"Columns", [NSString stringWithFormat:@"%ld", (long)report.page.columns]);
  if (fabs(report.page.columnSpacing - RDLDefaultColumnSpacing) > 0.0001)
    RDLAdd(page, @"ColumnSpacing", [self measurement:report.page.columnSpacing]);
  // A band with no height and nothing in it is not a band. Writing an empty
  // PageHeader is what made the next reader invent half an inch of paper.
  for (NSArray *pair in @[ @[ @"PageHeader", report.pageHeader ?: [NSNull null] ],
                           @[ @"PageFooter", report.pageFooter ?: [NSNull null] ] ]) {
    if (pair[1] == [NSNull null])
      continue;
    RDLBand *band = pair[1];
    if (band.height <= 0 && [band.items count] == 0)
      continue;
    NSXMLElement *el = RDLEl(pair[0]);
    [self addBand:band to:el];
    [page addChild:el];
  }
  if (report.page.style)
    RDLAddStyle(page, report.page.style);
  [section addChild:page];

  return root;
}

- (NSString *)XMLStringFromReport:(RDLReport *)report {
  NSXMLElement *root = [self rootForReport:report];
  RDLPutBackPreserved(root, report);
  NSXMLDocument *doc = [[NSXMLDocument alloc] initWithRootElement:root];
  [doc setVersion:@"1.0"];
  [doc setCharacterEncoding:@"utf-8"];
  // Pretty-printed: NSXML only adds whitespace between elements, and a
  // text-only element keeps its content exactly (verified by
  // RDLRunWriterWhitespaceChecks), so the file stays diff-friendly.
  return [doc XMLStringWithOptions:NSXMLNodePrettyPrint];
}

@end
