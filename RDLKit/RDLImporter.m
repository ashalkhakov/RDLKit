#import "RDLImporter.h"
#import "RDLDataProvider.h"
#import "RDLDocxReader.h"
#import "RDLTextAttributes.h"
#import <AppKit/AppKit.h>

// One dataset: the document says only what it needs, not where it comes from.
static NSString *const kRDLImportDataSetName = @"Data";

#pragma mark - Units and tuning

// Word measures type in points, RDL the page in inches.

static inline CGFloat RDLPointsToInches(CGFloat points) {
  return points / RDLPointsPerInch;
}

static inline CGFloat RDLInchesToPoints(CGFloat inches) {
  return inches * RDLPointsPerInch;
}

// Measuring against no width (padding wider than the box) makes a box hundreds of inches tall.
static const CGFloat kRDLMinimumTextWidthPoints = 8.0;

// About one line of ordinary text.
static const CGFloat kRDLEmptyParagraphHeight = 0.14;

// Thinner boxes cannot be grabbed in the designer.
static const CGFloat kRDLMinimumBoxHeight = 0.16;

static const CGFloat kRDLRuleHeight = 0.02;

// Room enough to drop something else into.
static const CGFloat kRDLMinimumBandHeight = 0.25;

// Only for deciding column breaks; rows are measured properly later.
static const CGFloat kRDLNominalRowHeight = 0.25;

// So a tab landing almost at the next stop still leaves something selectable.
static const CGFloat kRDLMinimumSegmentWidth = 0.2;

// A thinner report row cannot be clicked.
static const CGFloat kRDLMinimumRowHeight = 0.2;

// So a one-line document opens as a page, not a sliver.
static const CGFloat kRDLMinimumBodyHeight = 1.0;


#pragma mark - Measuring

// The item's style supplies what a run left unsaid, as in layout.
static NSAttributedString *RDLAttributedRuns(NSArray<RDLImportRun *> *runs, RDLStyle *base,
                                              RDLTextAlign alignment) {
  NSMutableAttributedString *out = [[NSMutableAttributedString alloc] init];
  for (RDLImportRun *run in runs) {
    NSString *text = run.fieldName ? [NSString stringWithFormat:@"{%@}", run.fieldName]
                                   : (run.text ?: @"");
    if ([text length] == 0)
      continue;
    RDLStyle *style = run.style ?: base;
    NSDictionary *attrs = [RDLTextAttributes attributesForStyle:style
                                                 paragraphAlign:alignment
                                                          scale:1.0];
    [out appendAttributedString:[[NSAttributedString alloc] initWithString:text
                                                               attributes:attrs]];
  }
  return out;
}

static CGFloat RDLPoints(RDLLength *length, CGFloat fallback) {
  return length ? [length points] : fallback;
}

// Allows for the padding both ways; nothing grows afterwards, so a short box clips its last line.
static CGFloat RDLBoxHeight(NSAttributedString *text, CGFloat width, RDLStyle *style) {
  if ([text length] == 0 || width <= 0)
    return 0;
  CGFloat padX = RDLPoints(style.paddingLeft, 0) + RDLPoints(style.paddingRight, 0);
  CGFloat padY = RDLPoints(style.paddingTop, 0) + RDLPoints(style.paddingBottom, 0);
  CGFloat usable = MAX(RDLInchesToPoints(width) - padX, kRDLMinimumTextWidthPoints);
  NSRect box = [text boundingRectWithSize:NSMakeSize(usable, CGFLOAT_MAX)
                                  options:NSStringDrawingUsesLineFragmentOrigin |
                                          NSStringDrawingUsesFontLeading];
  // A fractional shortfall still clips.
  return RDLPointsToInches(ceil(NSHeight(box)) + padY);
}

#pragma mark - Runs to a textbox

// Names its dataset (First(Fields!x.Value, "Data")): a box outside a data region has no rows in scope.
static RDLValue *RDLRunValue(RDLImportRun *run) {
  if (run.fieldName)
    return [RDLValue valueWithSource:[RDLValue sourceAggregating:@"First"
                                                            field:run.fieldName
                                                            scope:kRDLImportDataSetName]];
  return [RDLValue literal:run.text ?: @""];
}

static NSString *RDLRunDisplayText(RDLImportRun *run) {
  if (run.fieldName)
    return [NSString stringWithFormat:@"{%@}", run.fieldName];
  return run.text ?: @"";
}

// Paragraphs only when runs differ: the only way RDL can style one word apart from another.
static void RDLFillTextbox(RDLTextbox *box, NSArray<RDLImportRun *> *runs, RDLTextAlign alignment) {
  box.canGrow = NO;
  if ([runs count] == 0)
    return;
  BOOL uniform = [runs count] == 1;
  if (uniform) {
    RDLImportRun *only = [runs firstObject];
    box.value = RDLRunValue(only);
    if (only.style)
      box.style = only.style;
    if (alignment != RDLTextAlignUnspecified)
      box.style.textAlign = alignment;
    return;
  }
  // The textbox keeps the first run's style; each run says only how it differs.
  RDLParagraph *para = [[RDLParagraph alloc] init];
  if (alignment != RDLTextAlignUnspecified) {
    para.style = [[RDLStyle alloc] init];
    para.style.textAlign = alignment;
    box.style.textAlign = alignment;
  }
  for (RDLImportRun *run in runs) {
    RDLTextRun *out = [[RDLTextRun alloc] init];
    out.value = RDLRunValue(run);
    out.style = run.style;
    [para.runs addObject:out];
  }
  box.paragraphs = [NSMutableArray arrayWithObject:para];
}

#pragma mark - Naming

@interface RDLNamer : NSObject
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *counts;
@end
@implementation RDLNamer
- (instancetype)init {
  self = [super init];
  if (self)
    _counts = [NSMutableDictionary dictionary];
  return self;
}
// Text1, Text2, Table1.
- (NSString *)nameFor:(NSString *)prefix {
  NSInteger next = [_counts[prefix] integerValue] + 1;
  _counts[prefix] = @(next);
  return [NSString stringWithFormat:@"%@%ld", prefix, (long)next];
}
@end

#pragma mark - Naming a table's columns

// Latin headings only: a wrong transliteration is worse than an honest ColumnN. nil when it gives nothing.
static NSString *RDLFieldNameFromHeading(NSString *heading) {
  NSMutableString *name = [NSMutableString string];
  BOOL startOfWord = YES, sawLetter = NO;
  for (NSUInteger i = 0; i < [heading length]; i++) {
    unichar c = [heading characterAtIndex:i];
    BOOL letter = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z');
    BOOL digit = c >= '0' && c <= '9';
    if (!letter && !digit) {
      // A non-Latin letter disqualifies the heading rather than being dropped ("Τιμή (EUR)" is not "EUR").
      if ([[NSCharacterSet letterCharacterSet] characterIsMember:c])
        return nil;
      startOfWord = YES;
      continue;
    }
    if (letter)
      sawLetter = YES;
    if (digit && [name length] == 0)
      continue; // a field name cannot start with a digit
    unichar out = c;
    if (letter)
      out = startOfWord ? (unichar)toupper(c) : (unichar)tolower(c);
    [name appendFormat:@"%C", out];
    startOfWord = NO;
  }
  return sawLetter && [name length] ? name : nil;
}

static NSString *RDLCellText(RDLImportCell *cell) {
  NSMutableString *text = [NSMutableString string];
  for (RDLImportRun *run in cell.runs)
    [text appendString:RDLRunDisplayText(run)];
  return [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

// Column1..N where the heading says nothing; made unique, as two "Amount" columns are ordinary.
static NSArray<NSString *> *RDLFieldNamesForHeader(RDLImportRow *header, NSUInteger columnCount) {
  NSMutableArray<NSString *> *names = [NSMutableArray array];
  NSMutableSet<NSString *> *taken = [NSMutableSet set];
  NSUInteger cellIndex = 0;
  while ([names count] < columnCount) {
    NSString *heading = nil;
    NSUInteger span = 1;
    if (cellIndex < [header.cells count]) {
      RDLImportCell *cell = header.cells[cellIndex];
      heading = RDLFieldNameFromHeading(RDLCellText(cell));
      span = (NSUInteger)MAX(cell.columnSpan, 1);
    }
    cellIndex++;
    for (NSUInteger i = 0; i < span && [names count] < columnCount; i++) {
      // A merged heading names only its first column.
      NSString *candidate =
          (i == 0 && heading)
              ? heading
              : [NSString stringWithFormat:@"Column%lu", (unsigned long)([names count] + 1)];
      NSString *unique = candidate;
      for (NSUInteger n = 2; [taken containsObject:unique]; n++)
        unique = [NSString stringWithFormat:@"%@%lu", candidate, (unsigned long)n];
      [taken addObject:unique];
      [names addObject:unique];
    }
  }
  return names;
}

#pragma mark - Placement context

@interface RDLPlacement : NSObject
@property (nonatomic, strong) RDLNamer *namer;
// Supplies whatever a run left unsaid.
@property (nonatomic, strong) RDLStyle *base;
// From the document's settings.
@property (nonatomic, assign) CGFloat tabInterval;
@property (nonatomic, strong) NSMutableArray<RDLEmbeddedImage *> *images;
@property (nonatomic, strong) NSMutableArray<RDLDataSet *> *dataSets;
@property (nonatomic, strong) NSMutableArray<RDLDataSource *> *dataSources;
@property (nonatomic, strong) NSMutableArray<NSString *> *notes;
@end
@implementation RDLPlacement
@end

#pragma mark - Tables

// Static rows and columns, no dataset: making it data-driven is the user's next move.
static RDLTablix *RDLTablixForTable(RDLImportBlock *block, RDLNamer *namer, RDLStyle *base,
                                     CGFloat availableWidth, CGFloat *outHeight) {
  RDLTablix *tablix = [[RDLTablix alloc] init];
  tablix.name = [namer nameFor:@"Table"];

  // Scaled to fit if the document's widths overflow the body.
  NSMutableArray<NSNumber *> *widths =
      [block.columnWidths mutableCopy] ?: [NSMutableArray array];
  NSUInteger columnCount = [widths count];
  if (columnCount == 0) {
    for (RDLImportRow *row in block.rows)
      columnCount = MAX(columnCount, [row.cells count]);
    for (NSUInteger i = 0; i < columnCount; i++)
      [widths addObject:@(columnCount ? availableWidth / (CGFloat)columnCount : availableWidth)];
  }
  CGFloat total = 0;
  for (NSNumber *w in widths)
    total += [w doubleValue];
  if (total > availableWidth + 0.001 && total > 0) {
    CGFloat scale = availableWidth / total;
    for (NSUInteger i = 0; i < [widths count]; i++)
      widths[i] = @([widths[i] doubleValue] * scale);
    total = availableWidth;
  }

  RDLTablixBody *body = [[RDLTablixBody alloc] init];
  for (NSNumber *w in widths) {
    RDLTablixColumn *column = [[RDLTablixColumn alloc] init];
    column.width = [w doubleValue];
    [body.columns addObject:column];
  }

  RDLTablixHierarchy *rowHierarchy = [[RDLTablixHierarchy alloc] init];
  CGFloat tableHeight = 0;
  for (RDLImportRow *importRow in block.rows) {
    RDLTablixRow *row = [[RDLTablixRow alloc] init];
    NSUInteger columnIndex = 0;
    CGFloat rowHeight = 0;
    for (RDLImportCell *importCell in importRow.cells) {
      RDLTablixCell *cell = [[RDLTablixCell alloc] init];
      NSInteger span = MAX(importCell.columnSpan, 1);
      cell.colSpan = span > 1 ? span : 0;
      RDLTextbox *box = [[RDLTextbox alloc] init];
      box.name = [namer nameFor:@"Cell"];
      RDLFillTextbox(box, importCell.runs, RDLTextAlignUnspecified);
      cell.item = box;
      [row.cells addObject:cell];
      // RDL expects the covered columns as placeholders.
      CGFloat cellWidth = 0;
      for (NSInteger s = 0; s < span && columnIndex + (NSUInteger)s < [widths count]; s++)
        cellWidth += [widths[columnIndex + (NSUInteger)s] doubleValue];
      for (NSInteger s = 1; s < span; s++)
        [row.cells addObject:[[RDLTablixCell alloc] init]];
      columnIndex += (NSUInteger)span;
      rowHeight = MAX(rowHeight, RDLBoxHeight(RDLAttributedRuns(importCell.runs, base,
                                                                  RDLTextAlignUnspecified),
                                               cellWidth, box.style));
    }
    row.height = MAX(rowHeight, kRDLMinimumRowHeight);
    [body.rows addObject:row];
    tableHeight += row.height;

    RDLTablixMember *member = [[RDLTablixMember alloc] init];
    member.repeatOnNewPage = importRow.isHeader;
    if (importRow.isHeader)
      member.keepWithGroup = RDLKeepWithGroupAfter;
    [rowHierarchy.members addObject:member];
  }
  tablix.tablixBody = body;
  tablix.rowHierarchy = rowHierarchy;

  RDLTablixHierarchy *columnHierarchy = [[RDLTablixHierarchy alloc] init];
  for (NSUInteger i = 0; i < [widths count]; i++)
    [columnHierarchy.members addObject:[[RDLTablixMember alloc] init]];
  tablix.columnHierarchy = columnHierarchy;

  tablix.repeatColumnHeaders = YES;
  tablix.width = total;
  tablix.height = tableHeight;
  if (outHeight)
    *outHeight = tableHeight;
  return tablix;
}

// Each scaffolded dataset gets its own empty JSON source: each table came from somewhere different.
static NSString *RDLFreshSourceFor(NSString *dataSetName, RDLPlacement *placement) {
  RDLDataSource *source = [[RDLDataSource alloc] init];
  source.name = [placement.namer nameFor:[NSString stringWithFormat:@"%@Source", dataSetName ?: @"Data"]];
  source.dataProvider = RDLStringFromDataProviderKind(RDLDataProviderKindJSON);
  source.connectString = @"jsondata=[]";
  [placement.dataSources addObject:source];
  return source.name;
}

static void RDLGiveTableADataSet(RDLTablix *tablix, RDLImportBlock *block,
                                  RDLPlacement *placement, CGFloat *outHeight) {
  RDLDataSet *dataSet = [[RDLDataSet alloc] init];
  dataSet.name = [NSString stringWithFormat:@"%@Data", tablix.name];
  dataSet.dataSourceName = RDLFreshSourceFor(dataSet.name, placement);
  dataSet.commandText = @"$[*]";
  tablix.dataSetName = dataSet.name;
  [placement.dataSets addObject:dataSet];

  NSUInteger columnCount = [tablix.tablixBody.columns count];
  if ([block.rows count] < 2 || columnCount == 0) {
    dataSet.fields = @[];
    [placement.notes
        addObject:[NSString stringWithFormat:@"%@ is one row, so it was kept as layout and given "
                                             @"an empty dataset '%@' to bind to",
                                             tablix.name, dataSet.name]];
    return;
  }

  RDLImportRow *headerRow = [block.rows firstObject];
  NSArray<NSString *> *names = RDLFieldNamesForHeader(headerRow, columnCount);
  NSMutableArray<RDLField *> *fields = [NSMutableArray array];
  for (NSString *name in names) {
    RDLField *field = [[RDLField alloc] init];
    field.name = name;
    field.dataField = name;
    // Always String: the import cannot tell a quantity from a part number.
    field.dataType = RDLFieldDataTypeString;
    [fields addObject:field];
  }
  dataSet.fields = fields;

  // Headings keep the document's words; only field names are invented.
  NSMutableArray<RDLTablixColumnSpec *> *specs = [NSMutableArray array];
  NSUInteger cellIndex = 0;
  for (NSUInteger i = 0; i < columnCount; i++) {
    NSString *heading = @"";
    if (cellIndex < [headerRow.cells count]) {
      RDLImportCell *cell = headerRow.cells[cellIndex];
      heading = RDLCellText(cell);
      cellIndex += (NSUInteger)MAX(cell.columnSpan, 1);
    }
    [specs addObject:[RDLTablixColumnSpec columnWithHeader:heading
                                                     value:[RDLValue sourceReadingField:names[i]]
                                                     width:tablix.tablixBody.columns[i].width]];
  }

  RDLTablixRow *first = [tablix.tablixBody.rows firstObject];
  RDLTablixRow *second = [tablix.tablixBody.rows count] > 1 ? tablix.tablixBody.rows[1] : first;
  tablix.headerHeight = first.height;
  tablix.rowHeight = second.height;
  tablix.columnSpecs = specs;
  // Setting the specs has no side effect; this projects them onto the MS-RDL structures.
  [tablix rebuildTablix];
  tablix.height = tablix.headerHeight + tablix.rowHeight;
  if (outHeight)
    *outHeight = tablix.height;

  [placement.notes
      addObject:[NSString stringWithFormat:@"%@ became a data region over dataset '%@' (%@), "
                                           @"all fields String -- its %lu sample row%@ made way "
                                           @"for one bound row",
                                           tablix.name, dataSet.name,
                                           [names componentsJoinedByString:@", "],
                                           (unsigned long)([block.rows count] - 1),
                                           [block.rows count] == 2 ? @"" : @"s"]];
}

#pragma mark - Laying the blocks out

@interface RDLColumnBox : NSObject
@property (nonatomic, assign) CGFloat x, width;
@end
@implementation RDLColumnBox
@end

static NSArray<RDLColumnBox *> *RDLColumnsOf(RDLImportSection *section, CGFloat bodyWidth) {
  NSMutableArray *out = [NSMutableArray array];
  NSInteger count = MAX(section.columnCount, 1);
  CGFloat gutter = section.columnSpacing;
  CGFloat each = (bodyWidth - gutter * (CGFloat)(count - 1)) / (CGFloat)count;
  for (NSInteger i = 0; i < count; i++) {
    RDLColumnBox *box = [[RDLColumnBox alloc] init];
    box.x = (each + gutter) * (CGFloat)i;
    box.width = each;
    [out addObject:box];
  }
  return out;
}

#pragma mark - Tabs

// A report has no tab stops, so text after a tab is a second box; tabs advancing past nothing are dropped.
@interface RDLSegment : NSObject
@property (nonatomic, copy) NSArray<RDLImportRun *> *runs;
// The first segment starts at the paragraph indent.
@property (nonatomic, assign) CGFloat left;
@property (nonatomic, assign) RDLImportTabAlignment alignment;
// Kept until emission: it still advances the pen.
@property (nonatomic, assign) BOOL isBlank;
@end
@implementation RDLSegment
@end

// Strictly beyond `pen`; the document's regular interval when the paragraph has no stops.
static RDLImportTabStop *RDLNextTabStop(RDLImportBlock *block, CGFloat interval, CGFloat pen,
                                         CGFloat limit) {
  RDLImportTabStop *best = nil;
  for (RDLImportTabStop *stop in block.tabStops)
    if (stop.position > pen + 0.001 && (best == nil || stop.position < best.position))
      best = stop;
  if (best)
    return best;
  if (interval <= 0)
    return nil;
  CGFloat next = (floor(pen / interval) + 1) * interval;
  if (next > limit)
    return nil;
  RDLImportTabStop *stop = [[RDLImportTabStop alloc] init];
  stop.position = next;
  stop.alignment = RDLImportTabLeft;
  return stop;
}

static NSArray<RDLSegment *> *RDLSegmentsOfBlock(RDLImportBlock *block, CGFloat interval,
                                                   CGFloat width, RDLStyle *base) {
  NSMutableArray<RDLSegment *> *segments = [NSMutableArray array];
  NSMutableArray<RDLImportRun *> *current = [NSMutableArray array];
  NSMutableArray<NSNumber *> *tabsBefore = [NSMutableArray array];
  NSInteger pendingTabs = 0;
  for (RDLImportRun *run in block.runs) {
    if (run.isTab) {
      if ([current count]) {
        [segments addObject:({
          RDLSegment *seg = [[RDLSegment alloc] init];
          seg.runs = current;
          seg;
        })];
        [tabsBefore addObject:@(pendingTabs)];
        current = [NSMutableArray array];
        pendingTabs = 0;
      }
      pendingTabs++;
      continue;
    }
    [current addObject:run];
  }
  if ([current count]) {
    RDLSegment *seg = [[RDLSegment alloc] init];
    seg.runs = current;
    [segments addObject:seg];
    [tabsBefore addObject:@(pendingTabs)];
  }
  // Trailing tabs advance past the end of the text and are dropped with it.

  // Marked rather than removed: dropping it moved the following segment a whole tab stop left.
  NSCharacterSet *space = [NSCharacterSet whitespaceAndNewlineCharacterSet];
  for (RDLSegment *segment in segments) {
    BOOL anything = NO;
    for (RDLImportRun *run in segment.runs)
      if (run.fieldName || [[run.text stringByTrimmingCharactersInSet:space] length])
        anything = YES;
    segment.isBlank = !anything;
  }

  CGFloat pen = block.indentLeft;
  for (NSUInteger i = 0; i < [segments count]; i++) {
    RDLSegment *segment = segments[i];
    NSInteger tabs = [tabsBefore[i] integerValue];
    for (NSInteger t = 0; t < tabs; t++) {
      RDLImportTabStop *stop = RDLNextTabStop(block, interval, pen, width);
      if (stop == nil)
        break;
      pen = stop.position;
      segment.alignment = stop.alignment;
    }
    segment.left = pen;
    NSAttributedString *text = RDLAttributedRuns(segment.runs, base, block.alignment);
    NSRect measured = [text boundingRectWithSize:NSMakeSize(CGFLOAT_MAX, CGFLOAT_MAX)
                                          options:NSStringDrawingUsesLineFragmentOrigin |
                                                  NSStringDrawingUsesFontLeading];
    pen += RDLPointsToInches(NSWidth(measured));
  }
  return segments;
}

static CGFloat RDLPlaceBlocks(NSArray<RDLImportBlock *> *blocks, NSMutableArray<RDLItem *> *into,
                               CGFloat x, CGFloat y, CGFloat width, RDLPlacement *placement) {
  RDLNamer *namer = placement.namer;
  RDLStyle *base = placement.base;
  NSMutableArray<NSString *> *notes = placement.notes;
  CGFloat cursor = y;
  for (RDLImportBlock *block in blocks) {
    if (block.kind == RDLImportBlockTable) {
      CGFloat height = 0;
      RDLTablix *tablix = RDLTablixForTable(block, namer, base, width, &height);
      // One with rows also gets columns the designer can edit.
      RDLGiveTableADataSet(tablix, block, placement, &height);
      tablix.left = x;
      tablix.top = cursor;
      if (block.pageBreakBefore)
        tablix.pageBreak = RDLPageBreakLocationStart;
      [into addObject:tablix];
      cursor += height;
      // A placeholder in a table says the author already had data in mind.
      BOOL hasField = NO;
      for (RDLImportRow *row in block.rows)
        for (RDLImportCell *cell in row.cells)
          for (RDLImportRun *run in cell.runs)
            if (run.fieldName)
              hasField = YES;
      if (hasField && notes && [tablix.columnSpecs count] == 0)
        [notes addObject:[NSString stringWithFormat:
                                       @"%@ holds a placeholder: it is probably meant to be a data "
                                       @"region over a dataset, not a static table",
                                       tablix.name]];
      continue;
    }

    if (block.kind == RDLImportBlockImage) {
      RDLImage *image = [[RDLImage alloc] init];
      image.name = [namer nameFor:@"Image"];
      // Embedded: a path on the importing machine is no use elsewhere.
      RDLEmbeddedImage *embedded = [[RDLEmbeddedImage alloc] init];
      embedded.name = image.name;
      embedded.mimeType = block.imageMIME;
      embedded.imageData = block.imageData;
      [placement.images addObject:embedded];
      image.source = RDLImageSourceEmbedded;
      image.value = [RDLValue literal:embedded.name];
      // Word has already sized it.
      image.sizing = RDLImageSizingFitProportional;
      image.left = x;
      image.top = cursor;
      image.width = MIN(block.imageWidth, width);
      image.height = block.imageHeight;
      [into addObject:image];
      cursor += image.height + RDLPointsToInches(block.spaceAfter);
      continue;
    }
    if (block.kind == RDLImportBlockRule) {
      RDLLine *line = [[RDLLine alloc] init];
      line.name = [namer nameFor:@"Line"];
      line.left = x;
      line.top = cursor;
      line.width = MIN(block.imageWidth, width);
      line.height = 0; // a rule is a line, not a very short box
      [into addObject:line];
      cursor += MAX(block.imageHeight, kRDLRuleHeight);
      continue;
    }

    cursor += RDLPointsToInches(block.spaceBefore);
    NSAttributedString *text = RDLAttributedRuns(block.runs, base, block.alignment);
    if ([text length] == 0) {
      cursor += MAX(RDLPointsToInches(block.spaceAfter), kRDLEmptyParagraphHeight);
      continue;
    }
    NSArray<RDLSegment *> *segments =
        RDLSegmentsOfBlock(block, placement.tabInterval, width, base);
    NSString *kind = block.outlineLevel >= 0 ? @"Heading" : @"Text";
    CGFloat tallest = 0;
    for (NSUInteger i = 0; i < [segments count]; i++) {
      RDLSegment *segment = segments[i];
      if (segment.isBlank)
        continue;
      // Each segment runs to the next one's left edge, so boxes do not overlap.
      CGFloat right = width;
      for (NSUInteger j = i + 1; j < [segments count]; j++)
        if (!segments[j].isBlank) {
          right = segments[j].left;
          break;
        }
      CGFloat segmentWidth = MAX(right - segment.left, kRDLMinimumSegmentWidth);
      RDLTextbox *box = [[RDLTextbox alloc] init];
      box.name = [namer nameFor:kind];
      RDLFillTextbox(box, segment.runs, block.alignment);
      // A right or decimal stop becomes a right-aligned box ending there.
      if (segment.alignment == RDLImportTabRight || segment.alignment == RDLImportTabDecimal) {
        box.style.textAlign = RDLTextAlignRight;
      } else if (segment.alignment == RDLImportTabCenter) {
        box.style.textAlign = RDLTextAlignCenter;
      }
      box.left = x + segment.left;
      box.top = cursor;
      box.width = MIN(segmentWidth, width - segment.left);
      NSAttributedString *segmentText = RDLAttributedRuns(segment.runs, base, block.alignment);
      box.height = MAX(RDLBoxHeight(segmentText, box.width, box.style), kRDLMinimumBoxHeight);
      if (block.pageBreakBefore && i == 0)
        box.pageBreak = RDLPageBreakLocationStart;
      [into addObject:box];
      tallest = MAX(tallest, box.height);
    }
    if (tallest == 0) {
      // A paragraph of nothing but tabs.
      cursor += MAX(RDLPointsToInches(block.spaceAfter), kRDLEmptyParagraphHeight);
      continue;
    }
    cursor += tallest + RDLPointsToInches(block.spaceAfter);
  }
  return cursor - y;
}

@implementation RDLImporter

+ (RDLReport *)reportFromDocxData:(NSData *)data error:(NSError **)error {
  return [self reportFromDocxData:data notes:NULL error:error];
}

+ (RDLReport *)reportFromDocxData:(NSData *)data
                            notes:(NSArray<NSString *> **)outNotes
                            error:(NSError **)error {
  RDLImportDocument *document = [RDLDocxReader documentFromData:data error:error];
  if (document == nil)
    return nil;

  NSMutableArray<NSString *> *notes = [NSMutableArray array];
  RDLReport *report = [RDLReport emptyReportNamed:@"Imported"];
  RDLNamer *namer = [[RDLNamer alloc] init];

  // RDL has one page setup, so the first section decides; differing sections are reported.
  RDLImportSection *first = [document.sections firstObject] ?: [[RDLImportSection alloc] init];
  report.page.pageWidth = first.pageWidth;
  report.page.pageHeight = first.pageHeight;
  report.page.leftMargin = first.marginLeft;
  report.page.rightMargin = first.marginRight;
  report.page.topMargin = first.marginTop;
  report.page.bottomMargin = first.marginBottom;
  CGFloat bodyWidth = first.pageWidth - first.marginLeft - first.marginRight;
  report.width = bodyWidth;
  for (RDLImportSection *section in document.sections) {
    if (fabs(section.pageWidth - first.pageWidth) > 0.01 ||
        fabs(section.pageHeight - first.pageHeight) > 0.01) {
      [notes addObject:@"the document changes page size part way through; a report has one page "
                       @"size, and the first section's was used"];
      break;
    }
  }

  RDLStyle *base = report.body.style ?: [RDLStyle defaultStyle];

  // MS-RDL requires Query/DataSourceName, so every scaffolded dataset gets its own source.
  RDLPlacement *placement = [[RDLPlacement alloc] init];
  placement.namer = namer;
  placement.base = base;
  placement.tabInterval = document.defaultTabStop;
  placement.images = report.embeddedImages;
  placement.dataSets = report.dataSets;
  placement.dataSources = report.dataSources;
  placement.notes = notes;

  if ([document.fieldNames count]) {
    RDLDataSet *dataSet = [[RDLDataSet alloc] init];
    dataSet.name = kRDLImportDataSetName;
    dataSet.dataSourceName = RDLFreshSourceFor(dataSet.name, placement);
    dataSet.commandText = @"$[*]";
    NSMutableArray *fields = [NSMutableArray array];
    for (NSString *name in document.fieldNames) {
      RDLField *field = [[RDLField alloc] init];
      field.name = name;
      field.dataField = name;
      [fields addObject:field];
    }
    dataSet.fields = fields;
    [report.dataSets addObject:dataSet];
    [notes addObject:[NSString stringWithFormat:@"%lu placeholder%@ became fields of dataset '%@': %@",
                                                (unsigned long)[document.fieldNames count],
                                                [document.fieldNames count] == 1 ? @"" : @"s",
                                                kRDLImportDataSetName,
                                                [document.fieldNames componentsJoinedByString:@", "]]];
  }
  [notes addObjectsFromArray:document.unsupported ?: @[]];

  if ([document.headerBlocks count]) {
    NSMutableArray *items = [NSMutableArray array];
    CGFloat height = RDLPlaceBlocks(document.headerBlocks, items, 0, 0, bodyWidth, placement);
    [report.pageHeader.items addObjectsFromArray:items];
    report.pageHeader.height = MAX(height, kRDLMinimumBandHeight);
  } else {
    report.pageHeader.height = 0;
  }
  if ([document.footerBlocks count]) {
    NSMutableArray *items = [NSMutableArray array];
    CGFloat height = RDLPlaceBlocks(document.footerBlocks, items, 0, 0, bodyWidth, placement);
    [report.pageFooter.items addObjectsFromArray:items];
    report.pageFooter.height = MAX(height, kRDLMinimumBandHeight);
  } else {
    report.pageFooter.height = 0;
  }

  // Multi-column sections are balanced across columns, as Word does: a report has no flow.
  NSMutableArray<RDLItem *> *items = [NSMutableArray array];
  CGFloat cursor = 0;
  NSUInteger index = 0;
  while (index < [document.blocks count]) {
    NSInteger sectionIndex = document.blocks[index].sectionIndex;
    NSMutableArray<RDLImportBlock *> *run = [NSMutableArray array];
    while (index < [document.blocks count] &&
           document.blocks[index].sectionIndex == sectionIndex) {
      [run addObject:document.blocks[index]];
      index++;
    }
    RDLImportSection *section = sectionIndex < (NSInteger)[document.sections count]
                                    ? document.sections[(NSUInteger)sectionIndex]
                                    : first;
    NSArray<RDLColumnBox *> *columns = RDLColumnsOf(section, bodyWidth);
    if ([columns count] <= 1) {
      cursor += RDLPlaceBlocks(run, items, 0, cursor, bodyWidth, placement);
      continue;
    }

    NSMutableArray<NSNumber *> *heights = [NSMutableArray array];
    CGFloat totalHeight = 0;
    for (RDLImportBlock *block in run) {
      CGFloat height = 0;
      if (block.kind == RDLImportBlockTable) {
        height = kRDLNominalRowHeight * (CGFloat)[block.rows count];
      } else {
        height = RDLBoxHeight(RDLAttributedRuns(block.runs, base, block.alignment),
                               [columns firstObject].width, [RDLStyle defaultStyle]) +
                 RDLPointsToInches(block.spaceBefore + block.spaceAfter);
      }
      [heights addObject:@(height)];
      totalHeight += height;
    }
    CGFloat perColumn = totalHeight / (CGFloat)[columns count];
    NSUInteger blockIndex = 0;
    CGFloat tallest = 0;
    for (NSUInteger c = 0; c < [columns count] && blockIndex < [run count]; c++) {
      NSMutableArray *slice = [NSMutableArray array];
      CGFloat used = 0;
      BOOL last = (c + 1 == [columns count]);
      while (blockIndex < [run count] && (last || used < perColumn)) {
        [slice addObject:run[blockIndex]];
        used += [heights[blockIndex] doubleValue];
        blockIndex++;
      }
      CGFloat height =
          RDLPlaceBlocks(slice, items, columns[c].x, cursor, columns[c].width, placement);
      tallest = MAX(tallest, height);
    }
    cursor += tallest;
    [notes addObject:[NSString stringWithFormat:
                                   @"a %ld-column section was split across columns by height; "
                                   @"check where the break falls",
                                   (long)[columns count]]];
  }

  [report.body.items addObjectsFromArray:items];
  report.body.height = MAX(cursor, kRDLMinimumBodyHeight);

  if (outNotes)
    *outNotes = notes;
  return report;
}

@end
