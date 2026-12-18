/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// One render of a report into pages: the body planned, then each page placed.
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

// A body is never laid out shorter than this, in inches, however little room
// the page's margins, header and footer leave it.
static const CGFloat kRDLLeastBodyHeight = 0.5;

@implementation RDLLayoutSession {
  RDLReport *_report;
  NSDictionary<NSString *, NSString *> *_params;
  RDLRenderEnvironment *_environment;
  RDLParameterValues *_parameters;
  RDLEvalScope *_measure;
  CGFloat _bodyTop, _bodyBottom, _bodyAvail;
  NSMapTable<RDLItem *, RDLBodySpot *> *_plan;
  NSMapTable<RDLTablix *, NSArray *> *_expansions;
  NSHashTable<RDLTablix *> *_readsPageGlobals;
}

- (instancetype)initWithReport:(RDLReport *)report
                   paramValues:(NSDictionary<NSString *, NSString *> *)params
                   environment:(RDLRenderEnvironment *)environment {
  if ((self = [super init]) == nil)
    return nil;
  _report = report;
  _params = params ?: @{};
  _environment = environment ?: [[RDLRenderEnvironment alloc] init];
  // The parameters are worked out once, before anything reads them.
  _parameters = [[RDLParameterValues alloc] initWithReport:report supplied:params environment:_environment];
  _bodyTop = report.page.topMargin + report.pageHeader.height;
  _bodyBottom = report.page.pageHeight - report.page.bottomMargin - report.pageFooter.height;
  _bodyAvail = MAX(_bodyBottom - _bodyTop, kRDLLeastBodyHeight);
  _expansions = [NSMapTable strongToStrongObjectsMapTable];
  _readsPageGlobals = [NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
  return self;
}

// What every scope of this render starts with: the report, its parameters as
// given and as worked out, who asked and in what language, and the report's
// first dataset as the one read unless something names another.
- (RDLEvalScope *)renderScope {
  RDLEvalScope *scope = [[RDLEvalScope alloc] init];
  scope.report = _report;
  scope.executionTime = [NSDate date];
  scope.paramValues = _params;
  scope.parameterValues = _parameters;
  scope.userLanguage = _environment.userLanguage;
  scope.userID = _environment.userID;
  scope.documentBinder = _environment.documentBinder;
  scope.renderFormat = _environment.renderFormat;
  RDLApplyReportLanguage(scope, _report);
  if ([_report.dataSets count])
    scope.dataSet = _report.dataSets[0];
  return scope;
}

// Each body tablix's rows, laid out once where the plan puts it, for the
// column chunks, the page marks and every page it is placed on. Placing
// expanded it again on each page -- every row evaluated and measured once
// a page, so a long table took time in its rows times its pages. Its rows,
// their heights and their breaks are what the pages were cut from already,
// and what a page changes its cells are evaluated with when they are placed.
// But a tablix whose rows read a page's own globals while they were laid
// out -- a Hidden, a filter, a sort or a grown cell on Globals!PageNumber --
// came out as the measuring pass's page 0, not as the page it is placed on:
// that one is laid out again on each page, as it always was.
- (NSArray *)expansionOfTablix:(RDLTablix *)tablix {
  NSArray *insts = [_expansions objectForKey:tablix];
  if (insts == nil) {
    RDLPageGlobalReads *reads = [[RDLPageGlobalReads alloc] init];
    RDLEvalScope *watched = [_measure scopeBy:^(RDLEvalScope *s) {
      s.pageGlobalReads = reads;
    }];
    insts = RDLExpandTablix(tablix, _report, watched, _bodyAvail, [_plan objectForKey:tablix].top);
    [_expansions setObject:insts forKey:tablix];
    if (reads.happened)
      [_readsPageGlobals addObject:tablix];
  }
  return insts;
}

// The rows to place `tablix` with on a page: laid out once, unless they depend
// on the page; nil has placeTablix lay them out with the page's scope.
- (NSArray *)placedExpansionOfTablix:(RDLTablix *)tablix inScope:(RDLEvalScope *)pageScope {
  if (RDLIsHiddenExpr(tablix.hidden, pageScope))
    return nil;
  NSArray *insts = [self expansionOfTablix:tablix];
  return [_readsPageGlobals containsObject:tablix] ? nil : insts;
}

// Style/BackgroundImage for one instance, resolved the way an Image item is:
// an embedded image's bytes, or an external image's path or URL, with an `=`
// value evaluated first. A Database image has no bytes to give here.
static void RDLResolveBackgroundImage(RDLLaidOutItem *li, RDLBackgroundImage *image,
                                      RDLEvalScope *scope) {
  if (image.value == nil)
    return;
  NSString *type = nil, *named = nil;
  NSData *data = RDLImageBytes(image.source, image.value, image.mimeType, scope, &type, &named);
  if (data == nil && [named length] == 0)
    return;
  li.backgroundImageData = data;
  li.backgroundImageMIME = type;
  li.backgroundImageSrc = image.source == RDLImageSourceExternal ? named : nil;
  li.backgroundRepeat = image.repeat;
  li.backgroundPosition = image.position;
}

// HideDuplicates: a text box showing what the one above it in the same scope
// showed is left blank -- the idiom for writing a group's value once, at the
// top of its rows. The scope is named: a group, or the dataset. A new instance
// of that scope shows the value again, and so does a new page, since the
// memo is started afresh each time a tablix is placed on one.
static void RDLHideDuplicate(RDLTextbox *item, RDLLaidOutTextbox *laid, RDLEvalScope *scope) {
  NSString *key = [item.name length] ? item.name : [NSString stringWithFormat:@"%p", item];
  id instance = scope.groupRowsByName[item.hideDuplicates] ?: [NSNull null];
  NSString *text = laid.text ?: @"";
  NSArray *last = scope.shownDuplicates[key];
  scope.shownDuplicates[key] = @[ text, instance ];
  if (last != nil && last[1] == instance && [last[0] isEqualToString:text]) {
    laid.text = @"";
    laid.spans = nil;
  }
}

- (void)placeItem:(RDLItem *)item
          originX:(CGFloat)ox
          originY:(CGFloat)oy
            scope:(RDLEvalScope *)scope
           onPage:(RDLLaidOutPage *)page
            clipTop:(CGFloat)clipTop
         clipBottom:(CGFloat)clipBottom {
  if (RDLIsHiddenExpr(item.hidden, scope))
    return;
  if ([item isKindOfClass:[RDLTablix class]]) {
    // A tablix inside a rectangle or a cell: placed on the band being filled,
    // measured from its top, as a subreport's own tablix is.
    [self placeTablix:item
              originX:ox
            tablixTop:(oy + item.top - clipTop)
             sliceTop:0
              bodyTop:clipTop
           bodyBottom:clipBottom
                scope:scope
               onPage:page
              chunkX0:0
              chunkX1:0
                hLead:0];
    return;
  }
  CGFloat x = ox + item.left;
  CGFloat y = oy + item.top;
  CGFloat w = item.width;
  CGFloat h = item.height;
  NSMapTable<RDLItem *, NSNumber *> *offsets = nil;
  if ([item isKindOfClass:[RDLTextbox class]])
    h = RDLTextboxFittedHeight((RDLTextbox *)item, w, scope);
  else if ([item isKindOfClass:[RDLImage class]]) {
    NSSize box = RDLImageBoxSize((RDLImage *)item, scope);
    w = box.width;
    h = box.height;
  } else if ([item isKindOfClass:[RDLSubreport class]])
    // Culled by what it shows, not by its design box: a subreport that runs
    // on past the page it starts on is still there on the next one.
    h = MAX(h, RDLSubreportContentHeight((RDLSubreport *)item, scope, clipBottom - clipTop));
  else if ([item isKindOfClass:[RDLRectangle class]])
    h = RDLRectangleContentHeight((RDLRectangle *)item, y - clipTop, scope, clipBottom - clipTop,
                                  &offsets);
  if (y + h < clipTop || y > clipBottom)
    return;
  // The laid-out class mirrors the item's; Tablix never reaches here because it
  // has already been expanded into the elements below.
  RDLLaidOutItem *li = nil;
  if ([item isKindOfClass:[RDLTextbox class]])
    li = [[RDLLaidOutTextbox alloc] init];
  else if ([item isKindOfClass:[RDLLine class]])
    li = [[RDLLaidOutLine alloc] init];
  else if ([item isKindOfClass:[RDLImage class]])
    li = [[RDLLaidOutImage alloc] init];
  else if ([item isKindOfClass:[RDLChart class]])
    li = [[RDLLaidOutChart alloc] init];
  else
    li = [[RDLLaidOutRectangle alloc] init];
  li.name = item.name;
  li.x = x;
  li.y = y;
  li.w = w;
  li.h = h;
  li.zIndex = item.zIndex;
  li.style = RDLResolveStyle(item.style, scope);
  RDLResolveBackgroundImage(li, li.style.backgroundImage, scope);
  // An item's own Language is in force for it and for everything it contains,
  // which is what makes a Language on a rectangle or a tablix cell mean
  // anything. The rest of this call works in a scope of its own, so there is
  // nothing to put back on the way out -- and there were four ways out.
  if ([li.style.language length])
    scope = [scope scopeBy:^(RDLEvalScope *inner) { inner.language = li.style.language; }];
  if (item.hyperlink != nil) {
    NSString *url = [item.hyperlink evaluateTextInScope:scope];
    if ([url length])
      li.hyperlink = url;
  }
  if ([item isKindOfClass:[RDLTextbox class]]) {
    RDLTextbox *tb0 = (RDLTextbox *)item;
    RDLLaidOutTextbox *lt = (RDLLaidOutTextbox *)li;
    // A box of paragraphs is worth what they say, joined; a plain one its value.
    NSString *joined = nil;
    NSArray<RDLLaidOutParagraph *> *spans =
        [tb0.paragraphs count] ? RDLEvaluatedParagraphs(tb0, li.style ?: item.style, scope, &joined) : nil;
    id value = spans ? joined : [tb0.value evaluateInScope:scope];
    lt.text = [RDLExpression formatValue:value formatting:RDLFormattingOf(li.style ?: item.style, scope.language)];
    // TextAlign General -- the spec's default -- is settled here, where the
    // evaluated value still has a type. Everything downstream sees Left or
    // Right and needs to know nothing about it.
    li.style = RDLStyleResolvingGeneralAlign(li.style, value);
    if ([item.name length])
      scope.reportItemValues[item.name] = value ?: [NSNull null];
    if (spans) {
      lt.spans = spans;
      lt.text = joined;
    }
    if ([tb0.hideDuplicates length] && scope.shownDuplicates != nil)
      RDLHideDuplicate(tb0, lt, scope);
  } else if ([item isKindOfClass:[RDLImage class]]) {
    RDLImage *img0 = (RDLImage *)item;
    RDLLaidOutImage *lm = (RDLLaidOutImage *)li;
    // MS-RDL's default is AutoSize: an image that says nothing is drawn at
    // its own size, and its box is that size.
    lm.sizing =
        img0.sizing != RDLImageSizingUnspecified ? img0.sizing : RDLImageSizingAutoSize;
    NSString *type = nil, *named = nil;
    lm.imageData = RDLImageBytes(img0.source, img0.value, img0.mimeType, scope, &type, &named);
    lm.imageMIME = type;
    lm.imageSrc = named;
    NSSize natural = RDLImageNaturalSize(lm.imageData);
    lm.naturalWidth = natural.width;
    lm.naturalHeight = natural.height;
  } else if ([item isKindOfClass:[RDLChart class]]) {
    RDLLayOutChart((RDLChart *)item, (RDLLaidOutChart *)li, scope);
  } else if ([item isKindOfClass:[RDLSubreport class]]) {
    // The box itself is drawn -- a subreport may have a border and a
    // background like any other item -- and its report is rendered inside it.
    [page.items addObject:li];
    [self placeSubreport:(RDLSubreport *)item
                 originX:x
                 originY:y
                   scope:scope
                  onPage:page
                 clipTop:clipTop
              clipBottom:clipBottom];
    return;
  } else if ([item isKindOfClass:[RDLUnsupportedItem class]]) {
    [self placeUnsupported:(RDLUnsupportedItem *)item
                         x:x
                         y:y
                     scope:scope
                    onPage:page
                   clipTop:clipTop
                clipBottom:clipBottom];
    return;
  } else if ([item isKindOfClass:[RDLRectangle class]]) {
    [page.items addObject:li];
    for (RDLItem *child in item.childItems)
      [self placeItem:child
              originX:x
              originY:(y + [[offsets objectForKey:child] doubleValue])
                scope:scope
               onPage:page
              clipTop:clipTop
           clipBottom:clipBottom];
    return;
  }
  [page.items addObject:li];
}

// A line of text where the subreport would have been: the spec's error text
// when the definition could not be processed, and the report's own
// NoRowsMessage when it could but has nothing to say.
// A gauge, a map or a custom item this kit does not draw. A custom item's
// AltReportItem is what SSRS shows when the custom type is not installed, so
// that is drawn, filling the item's box. Anything else becomes a bordered box
// saying what should have been there, rather than a gap nobody can explain.
- (void)placeUnsupported:(RDLUnsupportedItem *)u
                       x:(CGFloat)x
                       y:(CGFloat)y
                   scope:(RDLEvalScope *)scope
                  onPage:(RDLLaidOutPage *)page
                 clipTop:(CGFloat)clipTop
              clipBottom:(CGFloat)clipBottom {
  RDLItem *alt = u.altItem;
  if (alt) {
    CGFloat l = alt.left, t = alt.top, w = alt.width, h = alt.height;
    alt.left = 0;
    alt.top = 0;
    alt.width = u.width;
    alt.height = u.height;
    [self placeItem:alt
            originX:x
            originY:y
              scope:scope
             onPage:page
            clipTop:clipTop
         clipBottom:clipBottom];
    alt.left = l;
    alt.top = t;
    alt.width = w;
    alt.height = h;
    return;
  }
  RDLStyle *style = [RDLStyle styleByMerging:nil
                                        over:RDLResolveStyle(u.style, scope)
                                                 ?: [RDLStyle defaultStyle]];
  RDLBorder *frame = [RDLBorder solidColor:@"#8a857c"];
  style.border = frame;
  style.borderLeft = frame;
  style.borderRight = frame;
  style.borderTop = frame;
  style.borderBottom = frame;
  style.backgroundColor = @"#f3f1ec";
  style.color = @"#5c574e";
  style.textAlign = RDLTextAlignCenter;
  style.verticalAlign = RDLVerticalAlignMiddle;
  NSString *what = [u.customType length]
                       ? [NSString stringWithFormat:@"%@ (%@)", u.rdlElementName, u.customType]
                       : u.rdlElementName;
  RDLLaidOutTextbox *lt = [[RDLLaidOutTextbox alloc] init];
  lt.name = u.name;
  lt.x = x;
  lt.y = y;
  lt.w = u.width;
  lt.h = u.height;
  lt.zIndex = u.zIndex;
  lt.style = style;
  lt.text = [NSString stringWithFormat:@"%@ '%@' - not supported", what, u.name ?: @""];
  [page.items addObject:lt];
}

- (void)placeMessage:(NSString *)text
             forItem:(RDLItem *)item
                   x:(CGFloat)x
                   y:(CGFloat)y
              onPage:(RDLLaidOutPage *)page
               scope:(RDLEvalScope *)scope {
  RDLLaidOutTextbox *lt = [[RDLLaidOutTextbox alloc] init];
  lt.name = item.name;
  lt.x = x;
  lt.y = y;
  lt.w = item.width;
  lt.h = item.height;
  lt.zIndex = item.zIndex;
  lt.style = RDLResolveStyle(item.style, scope);
  lt.text = text;
  [page.items addObject:lt];
}

// Whether a subreport has any data at all, which is what NoRowsMessage asks.
// A definition with no datasets is not empty -- a cover page made of text
// boxes has nothing to have rows -- so only one that has datasets and no rows
// in any of them counts.
static BOOL RDLSubreportHasNoRows(RDLReport *definition) {
  if ([definition.dataSets count] == 0)
    return NO;
  for (RDLDataSet *ds in definition.dataSets)
    if ([ds.rows count])
      return NO;
  return YES;
}

// A report rendered inside another one. MS-RDL: the definition's Body is what
// renders -- its page header, page footer and page size do not apply -- and
// the parameters the Subreport element names are evaluated out here, in the
// scope the item sits in, and handed over as that report's parameter values.
//
// Pagination stays the parent's: contents are placed at the subreport's own
// origin and clipped to the band being filled, so a subreport that runs past
// the bottom of the page continues on the next one, where the parent places it
// again with the origin moved up by a page.
- (void)placeSubreport:(RDLSubreport *)sub
               originX:(CGFloat)x
               originY:(CGFloat)y
                 scope:(RDLEvalScope *)outer
                onPage:(RDLLaidOutPage *)page
               clipTop:(CGFloat)clipTop
            clipBottom:(CGFloat)clipBottom {
  if (sub.definition == nil) {
    // The spec's own wording, so a report that fails here reads the same as it
    // would in the viewer people are coming from.
    [self placeMessage:@"Error: Subreport could not be shown"
               forItem:sub
                     x:x
                     y:y
                onPage:page
                 scope:outer];
    return;
  }
  RDLEvalScope *inner = RDLSubreportScope(sub, outer);
  NSMapTable *saved = RDLApplyDataSetFilters(sub.definition, inner);
  if (RDLSubreportHasNoRows(sub.definition)) {
    if ([sub.noRowsMessage length])
      [self placeMessage:sub.noRowsMessage forItem:sub x:x y:y onPage:page scope:inner];
    RDLRestoreDataSetRows(saved);
    return;
  }
  for (RDLItem *it in sub.definition.body.items) {
    if ([it isKindOfClass:[RDLTablix class]]) {
      // Placed on the page the parent is filling: the tablix's own top is
      // measured from the top of that band, which is what makes its rows land
      // where the subreport is and its page rules answer for this page.
      [self placeTablix:it
                originX:x
              tablixTop:(y + it.top - clipTop)
               sliceTop:0
                bodyTop:clipTop
             bodyBottom:clipBottom
                  scope:inner
                 onPage:page
                chunkX0:0
                chunkX1:0
                  hLead:0];
      continue;
    }
    [self placeItem:it
            originX:x
            originY:y
              scope:inner
             onPage:page
            clipTop:clipTop
         clipBottom:clipBottom];
  }
  RDLRestoreDataSetRows(saved);
}

- (void)placeTablixInst:(RDLTablixInst *)inst
                    tab:(RDLTablix *)tab
                     x0:(CGFloat)x0
                      y:(CGFloat)y
                  scope:(RDLEvalScope *)scope
                 onPage:(RDLLaidOutPage *)page
                clipTop:(CGFloat)clipTop
             clipBottom:(CGFloat)clipBottom
                chunkX0:(CGFloat)chunkX0
                chunkX1:(CGFloat)chunkX1
                  hLead:(CGFloat)hLead {
  if (y + inst.height < clipTop || y > clipBottom)
    return;
  // The instance's own scope for the whole of this call: a tablix nested in a
  // cell used to set these and put them back, because the cells after it in the
  // outer row read them.
  RDLDataSet *outerSet = scope.dataSet;
  scope = [scope scopeBy:^(RDLEvalScope *in) {
    if (inst.variableValues)
      in.variableValues = inst.variableValues;
    if (inst.row)
      in.row = inst.row;
    // Set whether or not there is a row: a group header has no row of its own
    // but is still inside the scopes that RowNumber, InScope and Level report.
    in.rowNumber = inst.rowNumber;
    in.regionRowNumber = inst.regionRowNumber;
    in.activeScopes = inst.activeScopes;
    in.recursionLevel = inst.recursionLevel;
    in.recursiveRows = inst.recursiveRows;
    in.dataSet = [in.report dataSetNamed:tab.dataSetName] ?: outerSet;
    if (inst.groupRows)
      in.groupRows = inst.groupRows;
  }];
  for (RDLTablixCellInst *cell in inst.cells) {
    if (cell.skip)
      continue;
    RDLItem *contents = cell.item;
    if (contents == nil)
      continue;
    CGFloat cellX = cell.xRel;
    CGFloat cellW = cell.width;
    if (chunkX1 > 0) {
      if (cell.rowHeader) {
        // Row headers/corner: shown on the first chunk, and repeated on later
        // chunks only when RepeatRowHeaders reserved room for them.
        if (chunkX0 > 1e-6 && hLead <= 0)
          continue;
      } else {
        CGFloat s = MAX(cellX, chunkX0);
        CGFloat e = MIN(cellX + cellW, chunkX1);
        if (e - s <= 1e-6)
          continue;
        cellX = hLead + (s - chunkX0);
        cellW = e - s;
      }
    }
    RDLEvalScope *cellScope = [scope scopeBy:^(RDLEvalScope *in) {
      in.groupRowsByName = RDLNamedRowsFor(inst, cell);
      in.nestedRegionRows = RDLRegionRowsFor(inst, cell);
    }];
    cellScope.rowNumber = inst.rowNumber;
    cellScope.regionRowNumber = inst.regionRowNumber;
    cellScope.activeScopes = inst.activeScopes;
    cellScope.recursionLevel = inst.recursionLevel;
    cellScope.recursiveRows = inst.recursiveRows;
    if (cell.colRows) {
      NSArray *base = inst.groupRows ?: (inst.row ? @[ inst.row ] : nil);
      NSArray *inter = RDLIntersectRows(base, cell.colRows);
      cellScope.groupRows = inter;
      cellScope.row = [inter firstObject];
    }
    CGFloat savedL = contents.left, savedT = contents.top, savedW = contents.width, savedH = contents.height;
    contents.left = 0;
    contents.top = 0;
    contents.width = cellW;
    contents.height = cell.height > 0 ? cell.height : inst.height;
    [self placeItem:contents
            originX:(x0 + cellX)
            originY:y
              scope:cellScope
             onPage:page
            clipTop:clipTop
         clipBottom:clipBottom];
    contents.left = savedL;
    contents.top = savedT;
    contents.width = savedW;
    contents.height = savedH;
  }
}

// Horizontal pagination: compute column chunks for a tablix wider than the
// available page width. Returns nil when the tablix fits. Each chunk is
// {x0, x1} in tablix-relative units; chunks after the first reserve room for
// repeated row headers (width headerW) when RepeatRowHeaders is set.
static NSArray<NSDictionary *> *RDLHChunks(NSArray<RDLTablixInst *> *insts, CGFloat headerW,
                                            BOOL repeatRowHeaders, CGFloat availW) {
  if (availW <= 0.01)
    return nil;
  CGFloat totalW = 0;
  NSMutableSet *edgeSet = [NSMutableSet set];
  for (RDLTablixInst *r in insts) {
    for (RDLTablixCellInst *c in r.cells) {
      if (c.skip)
        continue;
      CGFloat end = c.xRel + c.width;
      if (end > totalW)
        totalW = end;
      if (c.xRel > headerW + 1e-6)
        [edgeSet addObject:@(round(c.xRel * 1000) / 1000)];
    }
  }
  if (totalW <= availW + 0.01)
    return nil;
  NSMutableArray *edges = [[edgeSet allObjects] mutableCopy];
  [edges sortUsingSelector:@selector(compare:)];
  [edges addObject:@(totalW)];
  NSMutableArray *chunks = [NSMutableArray array];
  CGFloat x0 = 0;
  CGFloat lead = 0;
  NSUInteger i = 0;
  while (x0 < totalW - 1e-6 && [chunks count] < 200) {
    CGFloat cap = availW - lead;
    CGFloat x1 = x0;
    while (i < [edges count]) {
      CGFloat e = [edges[i] doubleValue];
      if (e <= x0 + 1e-6) {
        i++;
        continue;
      }
      if (e - x0 > cap + 0.01)
        break;
      x1 = e;
      i++;
    }
    if (x1 <= x0 + 1e-6) {
      // A single column wider than the page: advance to the next edge anyway.
      x1 = i < [edges count] ? [edges[i] doubleValue] : totalW;
      if (i < [edges count])
        i++;
    }
    [chunks addObject:@{ @"x0" : @(x0), @"x1" : @(x1) }];
    x0 = x1;
    lead = repeatRowHeaders ? headerW : 0;
  }
  return [chunks count] > 1 ? chunks : nil;
}

// The border one edge is drawn with: its own when it has one, else the style's
// shared Border.
static RDLBorder *RDLEffectiveEdge(RDLBorder *edge, RDLBorder *all) {
  if (edge && edge.style != RDLBorderStyleUnspecified && edge.style != RDLBorderStyleNone)
    return edge;
  return all ?: [RDLBorder none];
}

// Whether a style draws anything of its own: a background, or a border on any
// edge.
static BOOL RDLStylePaints(RDLStyle *style) {
  // Transparent is the default background, and paints nothing.
  if ([style.backgroundColor length] &&
      [style.backgroundColor caseInsensitiveCompare:@"Transparent"] != NSOrderedSame)
    return YES;
  if (style.backgroundGradientType != RDLGradientTypeUnspecified &&
      style.backgroundGradientType != RDLGradientTypeNone &&
      !RDLColorIsTransparent(style.backgroundGradientEndColor))
    return YES;
  if (style.backgroundImage.value != nil)
    return YES;
  for (RDLBorder *b in @[ style.border ?: [NSNull null], style.borderTop ?: [NSNull null],
                          style.borderBottom ?: [NSNull null], style.borderLeft ?: [NSNull null],
                          style.borderRight ?: [NSNull null] ])
    if ([b isKindOfClass:[RDLBorder class]] && b.style != RDLBorderStyleUnspecified &&
        b.style != RDLBorderStyleNone)
      return YES;
  return NO;
}

// Whether a row, an item or a whole tablix falls outside the page slice
// [sliceTop, sliceBot). One with no height -- empty text boxes that shrank --
// starting at the top of the slice is on it: taken to end above the slice, it
// was culled from every page, and a report of such rows laid out onto nothing.
// What paints a band's Style behind it, or nil when the style has nothing to
// paint. One above the lowest ZIndex, so the page's Style, at the lowest, stays
// under it.
static RDLItem *RDLBandBackground(RDLBand *band, NSString *name, CGFloat width, CGFloat height) {
  RDLStyle *style = band.style;
  if (style == nil || height <= 0 ||
      !([style.backgroundColor length] || (style.border && style.border.style != RDLBorderStyleNone)))
    return nil;
  RDLItem *background = [[RDLItem alloc] init];
  background.name = name;
  background.width = width;
  background.height = height;
  background.zIndex = NSIntegerMin + 1;
  background.style = style;
  return background;
}

static BOOL RDLRowOutsideSlice(CGFloat absY, CGFloat height, CGFloat sliceTop, CGFloat sliceBot) {
  if (absY >= sliceBot)
    return YES;
  CGFloat end = absY + height;
  return end < sliceTop || (height > 0 && end <= sliceTop);
}

- (void)placeTablix:(RDLItem *)item
            originX:(CGFloat)ox
          tablixTop:(CGFloat)tablixTop
            sliceTop:(CGFloat)sliceTop
           bodyTop:(CGFloat)bodyTop
        bodyBottom:(CGFloat)bodyBottom
             scope:(RDLEvalScope *)scope
            onPage:(RDLLaidOutPage *)page
           chunkX0:(CGFloat)chunkX0
           chunkX1:(CGFloat)chunkX1
             hLead:(CGFloat)hLead {
  [self placeTablix:item
            originX:ox
          tablixTop:tablixTop
           sliceTop:sliceTop
            bodyTop:bodyTop
         bodyBottom:bodyBottom
              scope:scope
             onPage:page
            chunkX0:chunkX0
            chunkX1:chunkX1
              hLead:hLead
           expanded:nil];
}

// `expanded` is the tablix's rows as RDLExpandTablix laid them out for this
// spot, when the caller has them already; nil expands it here.
- (void)placeTablix:(RDLItem *)item
            originX:(CGFloat)ox
          tablixTop:(CGFloat)tablixTop
            sliceTop:(CGFloat)sliceTop
           bodyTop:(CGFloat)bodyTop
        bodyBottom:(CGFloat)bodyBottom
             scope:(RDLEvalScope *)scope
            onPage:(RDLLaidOutPage *)page
           chunkX0:(CGFloat)chunkX0
           chunkX1:(CGFloat)chunkX1
             hLead:(CGFloat)hLead
          expanded:(NSArray *)expanded {
  // Hidden is on the tablix like on any item, and placeItem -- which checks
  // it for everything else -- never sees a tablix.
  if (RDLIsHiddenExpr(item.hidden, scope))
    return;
  CGFloat bodyAvail = bodyBottom - bodyTop;
  NSArray *insts = expanded ?: RDLExpandTablix((RDLTablix *)item, scope.report, scope, bodyAvail, tablixTop);
  CGFloat x0 = ox + item.left;
  CGFloat sliceBot = sliceTop + bodyAvail;
  // On a page the tablix continues onto, its header rows are drawn again at
  // the top; RDLApplyPageRules has left room for them.
  BOOL firstPage = RDLSliceIndex(tablixTop, bodyAvail) >= RDLSliceIndex(sliceTop, bodyAvail);
  NSUInteger repeatCount = firstPage ? 0 : RDLRepeatedHeaderCount(insts);
  BOOL any = NO;
  for (RDLTablixInst *r in insts) {
    CGFloat absY = tablixTop + r.yRel;
    if (RDLRowOutsideSlice(absY, RDLRowExtent(r), sliceTop, sliceBot))
      continue;
    any = YES;
    break;
  }
  if (!any)
    return;

  // The tablix's own Style -- its background and border -- drawn under its
  // cells, around the part of it on this page. It used to be ignored.
  RDLStyle *own = RDLResolveStyle(item.style, scope);
  if (RDLStylePaints(own)) {
    CGFloat pageTop = CGFLOAT_MAX, pageBottom = -CGFLOAT_MAX, right = 0, end = tablixTop;
    for (RDLTablixInst *r in insts) {
      for (RDLTablixCellInst *cell in r.cells)
        right = MAX(right, cell.xRel + cell.width);
      CGFloat absY = tablixTop + r.yRel;
      CGFloat extent = RDLRowExtent(r);
      end = MAX(end, absY + extent);
      if (RDLRowOutsideSlice(absY, extent, sliceTop, sliceBot))
        continue;
      pageTop = MIN(pageTop, bodyTop + (absY - sliceTop));
      pageBottom = MAX(pageBottom, bodyTop + (MIN(absY + extent, sliceBot) - sliceTop));
    }
    BOOL continuesFromBefore = !firstPage;
    BOOL continuesAfter = end > sliceBot + RDLPageEpsilon;
    if (continuesFromBefore)
      pageTop = bodyTop; // where the repeated header rows start
    RDLStyle *boxStyle = own;
    if (((RDLTablix *)item).omitBorderOnPageBreak && (continuesFromBefore || continuesAfter)) {
      // An edge that says None falls back to the shared Border -- None is also
      // what an edge nobody set says -- so an open edge is made by giving every
      // edge its own border and the shared one none.
      boxStyle = [RDLStyle styleByMerging:[[RDLStyle alloc] init] over:own];
      RDLBorder *all = own.border;
      boxStyle.border = [RDLBorder none];
      boxStyle.borderLeft = RDLEffectiveEdge(own.borderLeft, all);
      boxStyle.borderRight = RDLEffectiveEdge(own.borderRight, all);
      boxStyle.borderTop = continuesFromBefore ? [RDLBorder none] : RDLEffectiveEdge(own.borderTop, all);
      boxStyle.borderBottom =
          continuesAfter ? [RDLBorder none] : RDLEffectiveEdge(own.borderBottom, all);
    }
    RDLLaidOutRectangle *box = [[RDLLaidOutRectangle alloc] init];
    box.name = item.name;
    box.x = x0;
    box.y = pageTop;
    box.w = chunkX1 > 0 ? hLead + (chunkX1 - chunkX0) : right;
    box.h = MAX(pageBottom - pageTop, 0);
    box.style = boxStyle;
    [page.items addObject:box];
  }

  // Which duplicates have been shown is a fact about this page, so the walk
  // below works in a scope of its own with an empty store: what it marks as
  // shown does not follow the caller onto the next page.
  RDLEvalScope *pageScope = [scope scopeBy:^(RDLEvalScope *in) {
    in.shownDuplicates = [NSMutableDictionary dictionary];
  }];
  if (repeatCount > 0) {
    CGFloat hy = bodyTop;
    for (NSUInteger i = 0; i < repeatCount; i++) {
      RDLTablixInst *r = insts[i];
      [self placeTablixInst:r tab:(RDLTablix *)item x0:x0 y:hy scope:pageScope onPage:page clipTop:bodyTop clipBottom:bodyBottom
                     chunkX0:chunkX0 chunkX1:chunkX1 hLead:hLead];
      hy += r.height;
    }
  }
  NSDictionary *prev = scope.previousRow;
  NSUInteger index = 0;
  for (RDLTablixInst *r in insts) {
    if (index++ < repeatCount) {
      if (r.row)
        prev = r.row;
      continue;
    }
    CGFloat absY = tablixTop + r.yRel;
    if (RDLRowOutsideSlice(absY, RDLRowExtent(r), sliceTop, sliceBot)) {
      if (r.row)
        prev = r.row;
      continue;
    }
    pageScope.previousRow = prev;
    if (r.pieces == nil) {
      CGFloat pageY = bodyTop + (absY - sliceTop);
      [self placeTablixInst:r tab:(RDLTablix *)item x0:x0 y:pageY scope:pageScope onPage:page clipTop:bodyTop clipBottom:bodyBottom
                     chunkX0:chunkX0 chunkX1:chunkX1 hLead:hLead];
    } else {
      // A split row: the piece that falls on this page, drawn so that the
      // content it shows starts where the piece does, and cut to the piece.
      for (RDLRowPiece *piece in r.pieces) {
        CGFloat pieceTop = absY + piece.layoutTop;
        CGFloat pieceHeight = piece.contentBottom - piece.contentTop;
        if (RDLRowOutsideSlice(pieceTop, pieceHeight, sliceTop, sliceBot))
          continue;
        CGFloat pageTop = bodyTop + (pieceTop - sliceTop);
        NSUInteger from = [page.items count];
        [self placeTablixInst:r tab:(RDLTablix *)item x0:x0 y:(pageTop - piece.contentTop) scope:pageScope onPage:page
                       clipTop:bodyTop clipBottom:bodyBottom chunkX0:chunkX0 chunkX1:chunkX1 hLead:hLead];
        for (NSUInteger k = from; k < [page.items count]; k++) {
          RDLLaidOutItem *laid = page.items[k];
          laid.inPiece = YES;
          laid.pieceTop = MAX(pageTop, bodyTop);
          laid.pieceBottom = MIN(pageTop + pieceHeight, bodyBottom);
        }
      }
    }
    if (r.row)
      prev = r.row;
  }
}

// Page-break shift for a body item positioned at y0 with height h. A break at
// its start moves the item to the next slice boundary; `KeepTogether` avoids
// straddling a boundary when the item fits in one slice.
static CGFloat RDLBodyItemShift(RDLPageBreakLocation brk, BOOL keepTogether, CGFloat y0, CGFloat h,
                                CGFloat bodyAvail) {
  CGFloat into = RDLIntoSlice(y0, bodyAvail);
  if (into <= RDLPageEpsilon)
    return 0;
  if (RDLBreaksAtStart(brk))
    return bodyAvail - into;
  if (keepTogether && h <= bodyAvail + 0.001 && h > (bodyAvail - into) + 0.001)
    return bodyAvail - into;
  return 0;
}

// Lays out the body top to bottom. Doing it once, in order, is what makes page
// breaks cumulative: two items that both break at their start land on
// successive pages, because the second is pushed by the first's move before
// its own break is worked out.
static NSMapTable<RDLItem *, RDLBodySpot *> *RDLPlanBody(RDLReport *report, RDLEvalScope *scope,
                                                        CGFloat bodyAvail) {
  NSArray<RDLItem *> *ordered = RDLItemsByTop(report.body.items);
  NSMapTable *spots = [NSMapTable strongToStrongObjectsMapTable];
  for (NSUInteger i = 0; i < [ordered count]; i++) {
    RDLItem *it = ordered[i];
    CGFloat push = 0, floorY = 0;
    for (NSUInteger j = 0; j < i; j++) {
      RDLItem *above = ordered[j];
      if (above.top >= it.top)
        continue;
      RDLBodySpot *a = [spots objectForKey:above];
      push += a.pushesBelow;
      floorY = MAX(floorY, a.breakFloor);
    }
    RDLBodySpot *spot = [[RDLBodySpot alloc] init];
    spot.pageBreak = RDLEffectiveBreak(it.pageBreak, it.pageBreakDisabled, nil, scope);
    spot.pull = RDLPullFromAbove(ordered, i, ^CGFloat(NSUInteger j) {
      RDLBodySpot *a = [spots objectForKey:ordered[j]];
      return a.pull + a.shrink;
    });
    CGFloat y0 = MAX(it.top + push - spot.pull, floorY);
    CGFloat grown;
    if ([it isKindOfClass:[RDLTablix class]] && RDLIsHiddenExpr(it.hidden, scope)) {
      // A hidden tablix is not laid out, so it has nothing to grow by.
      spot.height = 0;
      grown = 0;
    } else if ([it isKindOfClass:[RDLTablix class]]) {
      // Expanded where it lands, so its own page rules answer for that page.
      RDLTablix *tb = (RDLTablix *)it;
      y0 += RDLBodyItemShift(spot.pageBreak, NO, y0, 0, bodyAvail);
      spot.height = RDLTablixHeight(tb, report, scope, bodyAvail, y0);
      CGFloat design = it.height > 0 ? it.height : (tb.headerHeight + tb.rowHeight);
      grown = spot.height - design;
    } else {
      grown = RDLItemContentHeight(it, it.width, y0, scope, bodyAvail) - it.height;
      spot.height = it.height + grown;
      CGFloat shift = RDLBodyItemShift(spot.pageBreak, it.keepTogether, y0, spot.height, bodyAvail);
      if (shift > 0) {
        // Moved to another page: a tablix inside it answers to that page now.
        y0 += shift;
        grown = RDLItemContentHeight(it, it.width, y0, scope, bodyAvail) - it.height;
        spot.height = it.height + grown;
      }
      spot.shrink = MAX(-grown, 0);
    }
    spot.top = y0;
    spot.pushesBelow = (y0 - (it.top + push - spot.pull)) + MAX(grown, 0);
    if (RDLBreaksAtEnd(spot.pageBreak)) {
      CGFloat bottom = y0 + spot.height;
      spot.breakFloor = ceil((bottom - RDLPageEpsilon) / bodyAvail) * bodyAvail;
    }
    [spots setObject:spot forKey:it];
  }
  return spots;
}

// Records which part of the page the items placed since `from` belong to.
static void RDLMarkRegion(RDLLaidOutPage *page, NSUInteger from, RDLLaidOutRegion region) {
  for (NSUInteger i = from; i < [page.items count]; i++)
    page.items[i].region = region;
}

- (NSArray<RDLLaidOutPage *> *)pages {
  RDLReport *report = _report;
  CGFloat mx = report.page.leftMargin;
  CGFloat my = report.page.topMargin;
  CGFloat headerH = report.pageHeader.height;
  CGFloat footerH = report.pageFooter.height;
  CGFloat bodyTop = _bodyTop, bodyBottom = _bodyBottom, bodyAvail = _bodyAvail;

  // The measuring scope: for dataset filters, the tablixes' rows and how far
  // everything grows.
  _measure = [self renderScope];
  RDLEvalScope *measure = _measure;
  // The report's code starts afresh for each render, as SSRS makes a new
  // instance of it each time.
  [report.codeModule reset];

  // Dataset-level filters apply to every consumer (details and aggregates).
  // Filter into locals; the report model's rows are restored before returning.
  NSMapTable *savedRows = RDLApplyDataSetFilters(report, measure);
  // Report Variables are worked out once, for the whole report.
  measure.variableValues = RDLEvaluateVariables(report.variables, nil, measure);

  NSMutableArray *tablixes = [NSMutableArray array];
  for (RDLItem *it in report.body.items)
    if ([it isKindOfClass:[RDLTablix class]])
      [tablixes addObject:it];

  _plan = RDLPlanBody(report, measure, bodyAvail);
  NSMapTable<RDLItem *, RDLBodySpot *> *plan = _plan;
  CGFloat expanded = 0, designBottom = 0;
  for (RDLItem *it in report.body.items) {
    RDLBodySpot *spot = [plan objectForKey:it];
    expanded = MAX(expanded, spot.top + spot.height);
    CGFloat designHeight = it.height;
    if (designHeight <= 0 && [it isKindOfClass:[RDLTablix class]])
      designHeight = [(RDLTablix *)it headerHeight] + [(RDLTablix *)it rowHeight];
    designBottom = MAX(designBottom, it.top + designHeight);
  }
  // The body is as tall as it was drawn plus what its items grew by, keeping
  // the space below them -- unless the report consumes that space, when the
  // growth takes it first.
  CGFloat bodyNeeded = report.consumeContainerWhitespace
                           ? MAX(report.body.height, expanded)
                           : MAX(expanded, report.body.height + MAX(expanded - designBottom, 0));
  NSInteger vTotal = (NSInteger)MAX(1, (NSInteger)ceil(bodyNeeded / bodyAvail));

  // Horizontal pagination: tablixes wider than the page split into column
  // chunks; extra pages are emitted to the right of each vertical slice.
  NSMapTable *chunkMap = [NSMapTable strongToStrongObjectsMapTable];
  NSInteger maxChunks = 1;
  for (RDLTablix *t in tablixes) {
    if (RDLIsHiddenExpr(t.hidden, measure))
      continue;
    NSArray *tInsts = [self expansionOfTablix:t];
    CGFloat availW = report.page.pageWidth - report.page.rightMargin - (mx + t.left);
    CGFloat hw = RDLHeaderWidth(t.rowHierarchy.members);
    NSArray *chunks = RDLHChunks(tInsts, hw, t.repeatRowHeaders, availW);
    if (chunks) {
      [chunkMap setObject:@{ @"chunks" : chunks, @"headerW" : @(hw) } forKey:t];
      maxChunks = MAX(maxChunks, (NSInteger)[chunks count]);
    }
  }
  // Columns: a physical page holds this many slices of the body side by side,
  // each as wide as the report and ColumnSpacing apart. Only a page renderer
  // lays them out -- PDF, as SSRS keeps columns to its page renderers -- and
  // only a body that does not also run across pages.
  NSInteger columns = _environment.renderFormat == RDLRenderFormatPDF && maxChunks == 1 ? MAX(report.page.columns, 1) : 1;
  CGFloat columnWidth = report.width > 0 ? report.width : report.page.pageWidth - mx - report.page.rightMargin;
  NSInteger physical = (vTotal + columns - 1) / columns;
  NSInteger total = physical * maxChunks;

  // ResetPageNumber/PageName: collect slice indices where a section starts or
  // a page name changes (from body items and tablix group breaks).
  NSMutableArray<NSDictionary *> *marks = [NSMutableArray array];
  for (RDLItem *it in report.body.items) {
    RDLBodySpot *spot = [plan objectForKey:it];
    if ([it isKindOfClass:[RDLTablix class]]) {
      if (RDLIsHiddenExpr(it.hidden, measure))
        continue;
      NSArray *insts = [self expansionOfTablix:(RDLTablix *)it];
      for (RDLTablixInst *inst in insts) {
        if (!inst.resetPageNumber && [inst.pageName length] == 0)
          continue;
        [marks addObject:@{
          @"slice" : @(RDLSliceIndex(spot.top + inst.yRel, bodyAvail)),
          @"reset" : @(inst.resetPageNumber),
          @"name" : inst.pageName ?: @""
        }];
      }
    } else if (it.resetPageNumber || it.pageName != nil) {
      // Evaluated here, the way the tablix path does it. Stored raw, the
      // RDLValue reached -[NSString length] further down and threw.
      NSString *named = it.pageName ? RDLAsStr(RDLEvalRow(it.pageName, nil, measure)) : @"";
      // The numbering restarts where the break is: on the page the item
      // starts, or for a break only at its end, on the page after it.
      BOOL onlyAtEnd = spot.pageBreak == RDLPageBreakLocationEnd;
      [marks addObject:@{
        @"slice" : @(RDLSliceIndex(spot.top, bodyAvail)),
        @"reset" : @(it.resetPageNumber && !onlyAtEnd),
        @"name" : named ?: @""
      }];
      if (it.resetPageNumber && RDLBreaksAtEnd(spot.pageBreak))
        [marks addObject:@{
          @"slice" : @(RDLSliceIndex(spot.breakFloor, bodyAvail)),
          @"reset" : @YES,
          @"name" : @""
        }];
    }
  }
  [marks sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
    return [a[@"slice"] compare:b[@"slice"]];
  }];

  // A band's Style painted behind the band: the body's behind every column of
  // it, and the page header's and footer's behind them, across the page between
  // the margins. Above the page's own Style, which is under everything.
  CGFloat acrossMargins = report.page.pageWidth - mx - report.page.rightMargin;
  RDLItem *bodyBG = RDLBandBackground(report.body, @"__BodyBackground",
                                      report.width > 0 ? report.width : acrossMargins, bodyAvail);
  RDLItem *headerBG = RDLBandBackground(report.pageHeader, @"__PageHeaderBackground", acrossMargins, headerH);
  RDLItem *footerBG = RDLBandBackground(report.pageFooter, @"__PageFooterBackground", acrossMargins, footerH);

  RDLItem *pageBG = nil;
  if (report.page.style) {
    pageBG = [[RDLItem alloc] init];
    pageBG.name = @"__PageBackground";
    pageBG.width = acrossMargins;
    pageBG.height = report.page.pageHeight - my - report.page.bottomMargin;
    pageBG.zIndex = NSIntegerMin;
    pageBG.style = report.page.style;
  }

  NSMutableArray *pages = [NSMutableArray array];
  for (NSInteger p = 1; p <= total; p++) {
    // Which physical page of the body this is: with columns, one holds several
    // slices of it, and page numbers and names count physical pages.
    NSInteger slot = (p - 1) / maxChunks;
    NSInteger chunkIdx = (p - 1) % maxChunks;
    NSInteger sectStart = 0;
    NSInteger nextSect = physical;
    NSString *pname = nil;
    for (NSDictionary *mk in marks) {
      NSInteger s = [mk[@"slice"] integerValue] / columns;
      BOOL rst = [mk[@"reset"] boolValue];
      if (rst && s <= slot && s > sectStart)
        sectStart = s;
      if (rst && s > slot && s < nextSect)
        nextSect = s;
      if (s <= slot && [mk[@"name"] length])
        pname = mk[@"name"];
    }
    if ([pname length] == 0 && report.initialPageName != nil) {
      // What the report calls its pages before a region or a group says
      // otherwise.
      pname = RDLAsStr(RDLEvalRow(report.initialPageName, nil, measure));
    }

    RDLEvalScope *scope = [self renderScope];
    scope.pageNumber = (slot - sectStart) * maxChunks + chunkIdx + 1;
    scope.totalPages = (nextSect - sectStart) * maxChunks;
    scope.overallPageNumber = p;
    scope.overallTotalPages = total;
    scope.pageName = pname;
    scope.variableValues = measure.variableValues;
    RDLLaidOutPage *page = [[RDLLaidOutPage alloc] init];
    page.index = p;
    page.width = report.page.pageWidth;
    page.height = report.page.pageHeight;
    page.bodyTop = bodyTop;
    page.bodyBottom = bodyBottom;

    BOOL showHeader = (p == 1 && report.pageHeader.printOnFirstPage) ||
                      (p == total && report.pageHeader.printOnLastPage) || (p != 1 && p != total);
    BOOL showFooter = (p == 1 && report.pageFooter.printOnFirstPage) ||
                      (p == total && report.pageFooter.printOnLastPage) || (p != 1 && p != total);
    if (p == 1 && p == total) {
      showHeader = report.pageHeader.printOnFirstPage;
      showFooter = report.pageFooter.printOnFirstPage;
    }

    for (NSInteger column = 0; column < columns; column++) {
      NSInteger sliceIdx = slot * columns + column;
      if (sliceIdx >= vTotal)
        break;
      CGFloat columnX = mx + (CGFloat)column * (columnWidth + report.page.columnSpacing);
      CGFloat sliceTop = (CGFloat)sliceIdx * bodyAvail;
      if (bodyBG)
        [self placeItem:bodyBG originX:columnX originY:bodyTop scope:scope onPage:page clipTop:bodyTop clipBottom:bodyBottom];
      for (RDLItem *item in report.body.items) {
        if ([item isKindOfClass:[RDLTablix class]])
          continue;
        if (chunkIdx != 0)
          continue;
        RDLBodySpot *spot = [plan objectForKey:item];
        if (RDLRowOutsideSlice(spot.top, spot.height, sliceTop, sliceTop + bodyAvail))
          continue;
        CGFloat saved = item.top;
        item.top = spot.top;
        [self placeItem:item
                originX:columnX
                originY:(bodyTop - sliceTop)
                  scope:scope
                 onPage:page
                clipTop:bodyTop
             clipBottom:bodyBottom];
        item.top = saved;
      }
      for (RDLTablix *t in tablixes) {
        RDLBodySpot *spot = [plan objectForKey:t];
        CGFloat tTop = spot.top;
        CGFloat tBot = tTop + spot.height;
        if (RDLRowOutsideSlice(tTop, tBot - tTop, sliceTop, sliceTop + bodyAvail))
          continue;
        CGFloat cx0 = 0, cx1 = 0, lead = 0;
        NSDictionary *ci = [chunkMap objectForKey:t];
        if (ci) {
          NSArray *chunks = ci[@"chunks"];
          if (chunkIdx >= (NSInteger)[chunks count])
            continue;
          cx0 = [chunks[(NSUInteger)chunkIdx][@"x0"] doubleValue];
          cx1 = [chunks[(NSUInteger)chunkIdx][@"x1"] doubleValue];
          if (chunkIdx > 0 && t.repeatRowHeaders)
            lead = [ci[@"headerW"] doubleValue];
        } else if (chunkIdx != 0) {
          continue;
        }
        [self placeTablix:t
                  originX:columnX
                tablixTop:tTop
                 sliceTop:sliceTop
                  bodyTop:bodyTop
               bodyBottom:bodyBottom
                    scope:scope
                   onPage:page
                  chunkX0:cx0
                  chunkX1:cx1
                    hLead:lead
                 expanded:[self placedExpansionOfTablix:t inScope:scope]];
      }
    }
    RDLMarkRegion(page, 0, RDLLaidOutRegionBody);
    // Page/Style: inside the margins, behind the page header, body and footer --
    // behind them because its ZIndex is the lowest, which the page's ordering
    // below puts first. It belongs to no region, so nothing clips it.
    if (pageBG)
      [self placeItem:pageBG originX:mx originY:my scope:scope onPage:page clipTop:0 clipBottom:report.page.pageHeight];

    // After the body: a page header or footer that says ReportItems!InvoiceNo
    // reads the value the body placed on this page, which is the most common
    // thing a running head does and the reason SSRS allows ReportItems there.
    if (showHeader) {
      NSUInteger from = [page.items count];
      if (headerBG)
        [self placeItem:headerBG originX:mx originY:my scope:scope onPage:page clipTop:0 clipBottom:report.page.pageHeight];
      for (RDLItem *it in report.pageHeader.items)
        [self placeItem:it originX:mx originY:my scope:scope onPage:page clipTop:0 clipBottom:report.page.pageHeight];
      RDLMarkRegion(page, from, RDLLaidOutRegionPageHeader);
    }
    if (showFooter) {
      NSUInteger from = [page.items count];
      CGFloat fy = report.page.pageHeight - report.page.bottomMargin - footerH;
      if (footerBG)
        [self placeItem:footerBG originX:mx originY:fy scope:scope onPage:page clipTop:0 clipBottom:report.page.pageHeight];
      for (RDLItem *it in report.pageFooter.items)
        [self placeItem:it originX:mx originY:fy scope:scope onPage:page clipTop:0 clipBottom:report.page.pageHeight];
      RDLMarkRegion(page, from, RDLLaidOutRegionPageFooter);
    }

    BOOL anyZ = NO;
    for (RDLLaidOutItem *li in page.items) {
      if (li.zIndex != 0) {
        anyZ = YES;
        break;
      }
    }
    if (anyZ) {
      [page.items sortWithOptions:NSSortStable
                  usingComparator:^NSComparisonResult(RDLLaidOutItem *a, RDLLaidOutItem *b) {
                    if (a.zIndex < b.zIndex)
                      return NSOrderedAscending;
                    if (a.zIndex > b.zIndex)
                      return NSOrderedDescending;
                    return NSOrderedSame;
                  }];
    }
    [pages addObject:page];
  }
  RDLRestoreDataSetRows(savedRows);
  return pages;
}

@end
