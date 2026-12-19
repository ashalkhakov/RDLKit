#import <Foundation/Foundation.h>
#import "RDLCompatibility.h"
#import "RDLReport.h"

// Reads a Word file into format-neutral blocks; placing them as report items is the importer's next step.

// A report cannot align on a decimal point; the importer treats Decimal as Right and says so.
typedef NS_ENUM(NSInteger, RDLImportTabAlignment) {
  RDLImportTabUnspecified = 0,
  RDLImportTabLeft,
  RDLImportTabCenter,
  RDLImportTabRight,
  RDLImportTabDecimal,
  // Removes an inherited stop.
  RDLImportTabClear,
};

@interface RDLImportTabStop : NSObject
@property (nonatomic, assign) CGFloat position; // inches from the left margin
@property (nonatomic, assign) RDLImportTabAlignment alignment;
@end

typedef NS_ENUM(NSInteger, RDLImportBlockKind) {
  RDLImportBlockParagraph = 0,
  RDLImportBlockTable,
  RDLImportBlockImage,
  // How Word documents draw horizontal lines.
  RDLImportBlockRule,
};

// Runs formatted alike are merged: Word splits them at spell-check and revision marks.
@interface RDLImportRun : NSObject
@property (nonatomic, copy) NSString *text;
// Only what the run set; the rest is inherited.
@property (nonatomic, strong) RDLStyle *style;
// The MERGEFIELD's name; the text is Word's placeholder display.
@property (nonatomic, copy) NSString *fieldName;
// Its own run, not "\t": a report has no tab stops, so placement decides what it means.
@property (nonatomic, assign) BOOL isTab;
@end

@interface RDLImportCell : NSObject
@property (nonatomic, copy) NSArray<RDLImportRun *> *runs;
// w:gridSpan
@property (nonatomic, assign) NSInteger columnSpan;
@end

@interface RDLImportRow : NSObject
@property (nonatomic, copy) NSArray<RDLImportCell *> *cells;
// Repeat as header row at the top of each page.
@property (nonatomic, assign) BOOL isHeader;
@end

@interface RDLImportBlock : NSObject
@property (nonatomic, assign) RDLImportBlockKind kind;
// Paragraph.
@property (nonatomic, copy) NSArray<RDLImportRun *> *runs;
@property (nonatomic, assign) RDLTextAlign alignment;
@property (nonatomic, assign) CGFloat spaceBefore, spaceAfter; // points
@property (nonatomic, assign) NSInteger outlineLevel;          // -1 = body text
@property (nonatomic, copy) NSString *styleName;               // w:pStyle
@property (nonatomic, assign) BOOL pageBreakBefore;
// Empty means the document's regular interval applies.
@property (nonatomic, copy) NSArray<RDLImportTabStop *> *tabStops;
@property (nonatomic, assign) CGFloat indentLeft;              // inches
// Table.
@property (nonatomic, copy) NSArray<RDLImportRow *> *rows;
@property (nonatomic, copy) NSArray<NSNumber *> *columnWidths; // inches
// Image and rule.
@property (nonatomic, strong) NSData *imageData;
@property (nonatomic, copy) NSString *imageMIME;
@property (nonatomic, assign) CGFloat imageWidth, imageHeight; // inches
@property (nonatomic, assign) NSInteger sectionIndex;
@end

// Only a section knows the page size and column count.
@interface RDLImportSection : NSObject
@property (nonatomic, assign) CGFloat pageWidth, pageHeight;                 // inches
@property (nonatomic, assign) CGFloat marginLeft, marginRight, marginTop, marginBottom;
@property (nonatomic, assign) NSInteger columnCount;   // 1 unless the section says otherwise
@property (nonatomic, assign) CGFloat columnSpacing;   // inches
@end

@interface RDLImportDocument : NSObject
@property (nonatomic, copy) NSArray<RDLImportBlock *> *blocks;
@property (nonatomic, copy) NSArray<RDLImportSection *> *sections;
// The first section's.
@property (nonatomic, copy) NSArray<RDLImportBlock *> *headerBlocks;
@property (nonatomic, copy) NSArray<RDLImportBlock *> *footerBlocks;
// In the order first seen; they become the scaffolded dataset's fields.
@property (nonatomic, copy) NSArray<NSString *> *fieldNames;
// From settings.xml; half an inch when the document does not say.
@property (nonatomic, assign) CGFloat defaultTabStop; // inches
// In words a person can act on.
@property (nonatomic, copy) NSArray<NSString *> *unsupported;
@end

@interface RDLDocxReader : NSObject
// nil when not a readable .docx; `error` says why.
+ (RDLImportDocument *)documentFromData:(NSData *)data error:(NSError **)error;

// {name} ranges over a paragraph's joined text (Word splits placeholders across runs); «…» is not a pattern, only MERGEFIELDs are.
+ (NSArray<NSValue *> *)placeholderRangesIn:(NSString *)text names:(NSArray<NSString *> **)outNames;
@end
