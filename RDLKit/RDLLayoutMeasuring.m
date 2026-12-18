/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// How tall things come out once laid out: text, images, rectangles,
// subreports and tablixes.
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

static CGFloat RDLEstimateTextHeight(NSString *text, RDLStyle *style, CGFloat widthIn);

// How tall text is in a box of this width, measured with the fonts it is drawn
// in: the same attributed string the PDF and the preview draw, fitted to the
// width inside the padding. It used to be estimated from the font size alone
// -- a line 1.35 times the size, a character 0.52 of it -- so a box of narrow
// letters grew as much as one of wide ones, and text past the estimate was cut
// off. The estimate stays for text there is no font to measure with.
#if !defined(__APPLE__)
// The space paragraphs ask for above and below themselves, in points. GNUstep's
// typesetter leaves paragraphSpacingBefore and paragraphSpacing out of the
// height it measures (and out of the rectangles it lays lines in); Cocoa counts
// them, so they are added back to the measured height on GNUstep.
static CGFloat RDLParagraphSpacingPoints(NSAttributedString *text) {
  CGFloat total = 0;
  NSString *plain = [text string];
  NSUInteger at = 0, length = [plain length];
  while (at < length) {
    NSRange paragraph = [plain paragraphRangeForRange:NSMakeRange(at, 0)];
    if (paragraph.length == 0)
      break;
    NSParagraphStyle *style = [text attribute:NSParagraphStyleAttributeName
                                      atIndex:paragraph.location
                               effectiveRange:NULL];
    if (style != nil)
      total += style.paragraphSpacingBefore + style.paragraphSpacing;
    at = NSMaxRange(paragraph);
  }
  return total;
}
#endif

static CGFloat RDLMeasureTextHeight(NSAttributedString *text, NSString *plain, RDLStyle *style,
                                    CGFloat widthIn) {
  if ([text length] == 0)
    return 0;
  if ([text attribute:NSFontAttributeName atIndex:0 effectiveRange:NULL] == nil)
    return RDLEstimateTextHeight(plain, style, widthIn);
  CGFloat padL = RDLPtToIn(style.paddingLeft, 0);
  CGFloat padR = RDLPtToIn(style.paddingRight, 0);
  CGFloat padT = RDLPtToIn(style.paddingTop, 0);
  CGFloat padB = RDLPtToIn(style.paddingBottom, 0);
  CGFloat usable = MAX(widthIn - padL - padR, 0.01) * RDLPointsPerInch;
  NSRect used = [text boundingRectWithSize:NSMakeSize(usable, CGFLOAT_MAX)
                                   options:NSStringDrawingUsesLineFragmentOrigin];
  CGFloat points = NSHeight(used);
#if !defined(__APPLE__)
  points += RDLParagraphSpacingPoints(text);
#endif
  return ceil(points) / RDLPointsPerInch + padT + padB;
}

static CGFloat RDLEstimateTextHeight(NSString *text, RDLStyle *style, CGFloat widthIn) {
  if ([text length] == 0)
    return 0;
  CGFloat fontIn = RDLPtToIn(style.fontSize, 10);
  // LineHeight when the style gives one; otherwise a line is a little taller
  // than the font.
  CGFloat lineH = RDLPtToIn(style.lineHeight, 0) > 0 ? RDLPtToIn(style.lineHeight, 0) : fontIn * 1.35;
  CGFloat charW = fontIn * 0.52;
  CGFloat padL = RDLPtToIn(style.paddingLeft, 0);
  CGFloat padR = RDLPtToIn(style.paddingRight, 0);
  CGFloat padT = RDLPtToIn(style.paddingTop, 0);
  CGFloat padB = RDLPtToIn(style.paddingBottom, 0);
  CGFloat usable = widthIn - padL - padR;
  if (usable < charW)
    usable = charW;
  NSInteger lines = 0;
  for (NSString *para in [text componentsSeparatedByString:@"\n"]) {
    NSInteger perLine = (NSInteger)floor(usable / charW);
    if (perLine < 1)
      perLine = 1;
    NSInteger need = (NSInteger)ceil((double)[para length] / (double)perLine);
    lines += MAX(need, 1);
  }
  return lines * lineH + padT + padB;
}

// A text box's text as it is drawn, in `st`, the style it resolves to in this
// scope; `plain` receives the same text without attributes.
static NSAttributedString *RDLTextboxText(RDLTextbox *item, RDLStyle *st, RDLEvalScope *scope,
                                          NSString **plain) {
  if ([item.paragraphs count]) {
    NSArray<RDLLaidOutParagraph *> *paragraphs = RDLEvaluatedParagraphs(item, st ?: item.style, scope, plain);
    return [RDLTextAttributes attributedStringForParagraphs:paragraphs baseStyle:st scale:1.0];
  }
  NSString *text = [RDLExpression formatValue:[RDLExpression evaluate:item.value scope:scope]
                                   formatting:RDLFormattingOf(st, scope.language)];
  if (plain)
    *plain = text;
  return [RDLTextAttributes attributedStringForText:text style:st scale:1.0];
}

// Height a textbox wants when CanGrow is on (>= design height).
// How tall a text box is once its text is in: taller when it can grow and the
// text needs more, shorter when it can shrink and the text needs less, and its
// design height otherwise.
CGFloat RDLTextboxFittedHeight(RDLTextbox *item, CGFloat width, RDLEvalScope *scope) {
  if (![item isKindOfClass:[RDLTextbox class]] || !(item.canGrow || item.canShrink) || scope == nil)
    return item.height;
  RDLStyle *st = RDLResolveStyle(item.style, scope);
  // Vertical text runs down the box, so its lines stack across it rather than
  // down it: there is nothing for the height to grow or shrink to.
  if (st.writingMode == RDLWritingModeVertical || st.writingMode == RDLWritingModeRotate270)
    return item.height;
  NSString *plain = nil;
  NSAttributedString *text = RDLTextboxText(item, st, scope, &plain);
  CGFloat needed = RDLMeasureTextHeight(text, plain, st ?: item.style, width > 0 ? width : item.width);
  if (needed > item.height)
    return item.canGrow ? needed : item.height;
  return item.canShrink ? needed : item.height;
}

// Where a text box's lines are, in inches from the top of a box `width` by
// `height`: `line` is given each line's top and bottom as the text is drawn --
// inside the padding, and lowered by VerticalAlign when the text is shorter
// than the box. Turned text has no lines across the box; the box is one line.
void RDLTextboxLines(RDLTextbox *item, CGFloat width, CGFloat height, RDLEvalScope *scope,
                            void (^line)(CGFloat top, CGFloat bottom)) {
  RDLStyle *st = RDLResolveStyle(item.style, scope) ?: item.style;
  if (st.writingMode == RDLWritingModeVertical || st.writingMode == RDLWritingModeRotate270) {
    line(0, height);
    return;
  }
  NSAttributedString *text = RDLTextboxText(item, st, scope, NULL);
  if ([text length] == 0)
    return;
  CGFloat padL = RDLPtToIn(st.paddingLeft, 0), padR = RDLPtToIn(st.paddingRight, 0);
  CGFloat padT = RDLPtToIn(st.paddingTop, 0), padB = RDLPtToIn(st.paddingBottom, 0);
  CGFloat usable = MAX(width - padL - padR, 0.01) * RDLPointsPerInch;
  NSTextStorage *storage = [[NSTextStorage alloc] initWithAttributedString:text];
  NSLayoutManager *layout = [[NSLayoutManager alloc] init];
  NSTextContainer *container =
      [[NSTextContainer alloc] initWithContainerSize:NSMakeSize(usable, CGFLOAT_MAX)];
  [container setLineFragmentPadding:0];
  // Drawn and measured text leaves the font's leading out -- neither asks for
  // it -- and a layout manager puts it in unless told not to, which set every
  // line a third of a point lower than it is drawn and cut pages mid-line.
  [layout setUsesFontLeading:NO];
  [layout addTextContainer:container];
  [storage addLayoutManager:layout];
  NSRange glyphs = [layout glyphRangeForTextContainer:container];
  CGFloat textHeight = ceil(NSHeight([layout usedRectForTextContainer:container])) / RDLPointsPerInch;
  CGFloat inner = height - padT - padB, lower = 0;
  if (textHeight < inner && st.verticalAlign == RDLVerticalAlignMiddle)
    lower = (inner - textHeight) / 2;
  else if (textHeight < inner && st.verticalAlign == RDLVerticalAlignBottom)
    lower = inner - textHeight;
  NSUInteger index = glyphs.location;
  while (index < NSMaxRange(glyphs)) {
    NSRange lineGlyphs = NSMakeRange(0, 0);
    NSRect fragment = [layout lineFragmentRectForGlyphAtIndex:index effectiveRange:&lineGlyphs];
    if (lineGlyphs.length == 0)
      break;
    CGFloat top = padT + lower + NSMinY(fragment) / RDLPointsPerInch;
    line(top, top + NSHeight(fragment) / RDLPointsPerInch);
    index = NSMaxRange(lineGlyphs);
  }
}


CGFloat RDLTablixHeight(RDLTablix *item, RDLReport *report, RDLEvalScope *scope, CGFloat bodyAvail,
                               CGFloat tablixTop);
CGFloat RDLRectangleContentHeight(RDLRectangle *rect, CGFloat top, RDLEvalScope *scope,
                                         CGFloat bodyAvail, NSMapTable<RDLItem *, NSNumber *> **offsets);

// How tall an item wants to be once what it holds has grown: a text box to its
// text, a subreport to the report inside it, a tablix to its rows and a
// rectangle to what it contains. A detail row showing one of them is as tall
// as what it shows, which is the whole point of putting one there. `top` is
// where the item starts in body coordinates, which a tablix's page rules
// answer to.
// An image that states no resolution is read by AppKit at 72 dpi and by .NET,
// and so SSRS, at 96.

// What an image's bytes are, read off their first bytes, for one whose type is
// not said: PNG, JPEG, GIF or BMP. nil for anything else.
static NSString *RDLImageMIMETypeOfData(NSData *data) {
  const unsigned char *b = [data bytes];
  NSUInteger n = [data length];
  if (n >= 4 && b[0] == 0x89 && b[1] == 'P' && b[2] == 'N' && b[3] == 'G')
    return @"image/png";
  if (n >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF)
    return @"image/jpeg";
  if (n >= 4 && b[0] == 'G' && b[1] == 'I' && b[2] == 'F' && b[3] == '8')
    return @"image/gif";
  if (n >= 2 && b[0] == 'B' && b[1] == 'M')
    return @"image/bmp";
  return nil;
}

// An image's own size in inches: its pixels at the resolution it states, or at
// 96 dpi when it states none. NSZeroSize when the bytes are not an image.
NSSize RDLImageNaturalSize(NSData *data) {
  if ([data length] == 0)
    return NSZeroSize;
  NSBitmapImageRep *rep = [NSBitmapImageRep imageRepWithData:data];
  if (rep == nil || [rep pixelsWide] <= 0 || [rep pixelsHigh] <= 0 || rep.size.width <= 0 || rep.size.height <= 0)
    return NSZeroSize;
  CGFloat dpiX = [rep pixelsWide] * RDLPointsPerInch / rep.size.width;
  CGFloat dpiY = [rep pixelsHigh] * RDLPointsPerInch / rep.size.height;
  if (fabs(dpiX - RDLPointsPerInch) < 0.5)
    dpiX = RDLPixelsPerInch;
  if (fabs(dpiY - RDLPointsPerInch) < 0.5)
    dpiY = RDLPixelsPerInch;
  return NSMakeSize([rep pixelsWide] / dpiX, [rep pixelsHigh] / dpiY);
}

// The bytes an external image names: through the host's binder, which reads
// a relative location beside the report and a remote one only if allowed; with
// no binder, only an absolute path or file URL.
static NSData *RDLExternalImageData(NSString *location, RDLEvalScope *scope) {
  if ([location length] == 0)
    return nil;
  if (scope.documentBinder)
    return [scope.documentBinder dataAtLocation:location error:NULL];
  NSURL *url = [NSURL URLWithString:location];
  if (url.isFileURL)
    return [NSData dataWithContentsOfURL:url];
  if ([location isAbsolutePath])
    return [NSData dataWithContentsOfFile:location];
  return nil;
}

// An image's bytes as its Source says: an embedded image's by name, an
// external one's from where it names, a Database one's as its value evaluates
// -- bytes, or nothing. `mimeType` is what they are: the embedded image's, the
// Database image's MIMEType, or read off the bytes. `name` is the value itself.
NSData *RDLImageBytes(RDLImageSource source, NSString *value, NSString *declaredType, RDLEvalScope *scope,
                             NSString **mimeType, NSString **name) {
  NSData *data = nil;
  NSString *type = nil;
  if (source == RDLImageSourceDatabase) {
    id bytes = [RDLValue valueWithSource:value] ? [[RDLValue valueWithSource:value] evaluateInScope:scope] : nil;
    data = [bytes isKindOfClass:[NSData class]] ? bytes : nil;
    type = declaredType;
  } else {
    NSString *text = [RDLExpr isExpressionSource:value] ? [RDLExpression evaluateText:value scope:scope] : value;
    if (name)
      *name = text;
    if (source == RDLImageSourceEmbedded) {
      RDLEmbeddedImage *embedded = [scope.report embeddedImageNamed:text];
      data = embedded.imageData;
      type = embedded.mimeType;
    } else {
      data = RDLExternalImageData(text, scope);
    }
  }
  if (mimeType)
    *mimeType = [type length] ? type : RDLImageMIMETypeOfData(data);
  return [data length] ? data : nil;
}

// The box an image is laid out in: an AutoSize one -- MS-RDL's default -- takes
// the image's own size, growing or shrinking to it; any other keeps its own.
NSSize RDLImageBoxSize(RDLImage *image, RDLEvalScope *scope) {
  NSSize box = NSMakeSize(image.width, image.height);
  if (scope == nil || (image.sizing != RDLImageSizingUnspecified && image.sizing != RDLImageSizingAutoSize))
    return box;
  NSSize natural = RDLImageNaturalSize(RDLImageBytes(image.source, image.value, image.mimeType, scope, NULL, NULL));
  return natural.width > 0 ? natural : box;
}

CGFloat RDLItemContentHeight(RDLItem *item, CGFloat width, CGFloat top, RDLEvalScope *scope,
                                    CGFloat bodyAvail) {
  if ([item isKindOfClass:[RDLImage class]])
    return RDLImageBoxSize((RDLImage *)item, scope).height;
  if ([item isKindOfClass:[RDLSubreport class]])
    return MAX(item.height, RDLSubreportContentHeight((RDLSubreport *)item, scope, bodyAvail));
  if ([item isKindOfClass:[RDLTablix class]]) {
    if (scope == nil || RDLIsHiddenExpr(item.hidden, scope))
      return item.height;
    return RDLTablixHeight((RDLTablix *)item, scope.report, scope, bodyAvail, top);
  }
  if ([item isKindOfClass:[RDLRectangle class]])
    return RDLRectangleContentHeight((RDLRectangle *)item, top, scope, bodyAvail, NULL);
  return RDLTextboxFittedHeight((RDLTextbox *)item, width, scope);
}

// How far an item moves up because what is directly above it shrank: as far as
// the nearest items above it that overlap it across the page moved up and
// shrank, the least of them -- so nothing slides under an item beside the one
// that shrank, and nothing moves up when no item above it shrank at all.
// `carried(j)` is how far the j-th item moved up plus how much it shrank.
CGFloat RDLPullFromAbove(NSArray<RDLItem *> *ordered, NSUInteger i,
                               CGFloat (^carried)(NSUInteger j)) {
  RDLItem *it = ordered[i];
  CGFloat nearest = -CGFLOAT_MAX;
  for (NSUInteger j = 0; j < i; j++) {
    RDLItem *above = ordered[j];
    BOOL across = above.left < it.left + it.width - 1e-6 && it.left < above.left + above.width - 1e-6;
    if (across && above.top + above.height <= it.top + 1e-3)
      nearest = MAX(nearest, above.top + above.height);
  }
  if (nearest == -CGFLOAT_MAX)
    return 0;
  CGFloat pull = CGFLOAT_MAX;
  for (NSUInteger j = 0; j < i; j++) {
    RDLItem *above = ordered[j];
    BOOL across = above.left < it.left + it.width - 1e-6 && it.left < above.left + above.width - 1e-6;
    if (across && fabs(above.top + above.height - nearest) < 1e-3)
      pull = MIN(pull, carried(j));
  }
  return MAX(pull, 0);
}

// Items in the order they are laid out, top to bottom; items level with each
// other keep the order they were written in.
NSArray<RDLItem *> *RDLItemsByTop(NSArray<RDLItem *> *items) {
  return [items sortedArrayWithOptions:NSSortStable
                       usingComparator:^NSComparisonResult(RDLItem *a, RDLItem *b) {
                         if (a.top < b.top)
                           return NSOrderedAscending;
                         if (a.top > b.top)
                           return NSOrderedDescending;
                         return NSOrderedSame;
                       }];
}

CGFloat RDLTablixHeight(RDLTablix *item, RDLReport *report, RDLEvalScope *scope, CGFloat bodyAvail,
                                CGFloat tablixTop) {
  NSArray *insts = RDLExpandTablix(item, report, scope, bodyAvail, tablixTop);
  if ([insts count] == 0)
    return item.height;
  RDLTablixInst *last = [insts lastObject];
  return last.yRel + RDLRowExtent(last);
}

// A rectangle is a small body of its own: an item that grows pushes down the
// items below it, and the rectangle is as tall as the lowest of them. Hands
// back how far each item is pushed when `offsets` asks, for placement to use.
CGFloat RDLRectangleContentHeight(RDLRectangle *rect, CGFloat top, RDLEvalScope *scope,
                                         CGFloat bodyAvail, NSMapTable<RDLItem *, NSNumber *> **offsets) {
  NSArray<RDLItem *> *children = RDLItemsByTop(rect.childItems);
  NSMapTable *pushes = [NSMapTable strongToStrongObjectsMapTable];
  NSMutableArray<NSNumber *> *growth = [NSMutableArray array];
  NSMutableArray<NSNumber *> *carried = [NSMutableArray array];
  CGFloat contentBottom = 0, designBottom = 0;
  for (NSUInteger i = 0; i < [children count]; i++) {
    RDLItem *child = children[i];
    CGFloat push = 0;
    for (NSUInteger j = 0; j < i; j++)
      if (children[j].top < child.top)
        push += [growth[j] doubleValue];
    CGFloat pull = RDLPullFromAbove(children, i, ^CGFloat(NSUInteger j) {
      return [carried[j] doubleValue];
    });
    CGFloat offset = push - pull;
    CGFloat h = RDLItemContentHeight(child, child.width, top + child.top + offset, scope, bodyAvail);
    [growth addObject:@(MAX(h - child.height, 0))];
    // A tablix with fewer rows than it was drawn with does not pull anything up.
    BOOL shrinks = ![child isKindOfClass:[RDLTablix class]];
    [carried addObject:@(pull + (shrinks ? MAX(child.height - h, 0) : 0))];
    [pushes setObject:@(offset) forKey:child];
    contentBottom = MAX(contentBottom, child.top + offset + h);
    designBottom = MAX(designBottom, child.top + child.height);
  }
  // Grown contents take the space below them only when the report says so;
  // otherwise the rectangle grows by as much as they did, and keeps that space.
  CGFloat bottom = scope.report.consumeContainerWhitespace
                       ? MAX(rect.height, contentBottom)
                       : MAX(contentBottom, rect.height + MAX(contentBottom - designBottom, 0));
  if (offsets)
    *offsets = pushes;
  return bottom;
}

// Dataset-level filters apply to every consumer of a dataset -- details and
// aggregates alike -- so they are applied once, into the model's rows, and put
// back afterwards. Two callers need exactly this: the report being laid out,
// and each subreport, whose filters see the parameter values it was handed and
// so answer differently in every detail row.
RDLEvalScope *RDLSubreportScope(RDLSubreport *sub, RDLEvalScope *outer) {
  RDLEvalScope *inner = [[RDLEvalScope alloc] init];
  inner.report = sub.definition;
  [sub.definition.codeModule reset];
  inner.executionTime = outer.executionTime;
  inner.userID = outer.userID;
  inner.documentBinder = outer.documentBinder;
  inner.renderFormat = outer.renderFormat;
  inner.userLanguage = outer.userLanguage;
  inner.pageNumber = outer.pageNumber;
  inner.totalPages = outer.totalPages;
  inner.overallPageNumber = outer.overallPageNumber;
  inner.overallTotalPages = outer.overallTotalPages;
  inner.pageName = outer.pageName;
  inner.pageGlobalReads = outer.pageGlobalReads;
  // The culture in force where the subreport sits, unless the definition names
  // one of its own -- the same inheritance an item's Language gets.
  inner.language = outer.language;
  NSMutableDictionary *values = [NSMutableDictionary dictionary];
  for (RDLSubreportParameter *p in sub.parameters) {
    if ([p.name length] == 0)
      continue;
    // Omit says "do not pass this one at all", which is not the same as
    // passing nothing: the subreport falls back to its own default.
    if (p.omit != nil && [p.omit evaluateBoolInScope:outer])
      continue;
    id v = [p.value evaluateInScope:outer];
    if (v != nil)
      values[p.name] = v;
  }
  inner.paramValues = values;
  RDLApplyReportLanguage(inner, sub.definition);
  if ([sub.definition.dataSets count])
    inner.dataSet = sub.definition.dataSets[0];
  // The subreport's own Variables; the parent's are not in its scope.
  inner.variableValues = RDLEvaluateVariables(sub.definition.variables, nil, inner);
  return inner;
}

// How tall a subreport's contents are once expanded, in the space available.
// The definition's Body is what renders; its page header, footer and page size
// do not apply to a report used as a subreport.
CGFloat RDLSubreportContentHeight(RDLSubreport *sub, RDLEvalScope *outer, CGFloat bodyAvail) {
  if (sub.definition == nil)
    return 0;
  RDLEvalScope *inner = RDLSubreportScope(sub, outer);
  NSMapTable *saved = RDLApplyDataSetFilters(sub.definition, inner);
  CGFloat bottom = 0;
  for (RDLItem *it in sub.definition.body.items) {
    if ([it isKindOfClass:[RDLTablix class]] && RDLIsHiddenExpr(it.hidden, inner))
      continue;
    CGFloat h = RDLItemContentHeight(it, it.width, it.top, inner, bodyAvail);
    bottom = MAX(bottom, it.top + h);
  }
  RDLRestoreDataSetRows(saved);
  return MAX(bottom, sub.definition.body.height);
}
