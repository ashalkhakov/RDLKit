/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// What the parts of RDLEditor -- RDLEditor.m, and its data, arranging and
// structure categories -- share: the editor's own state, and the helpers more
// than one of them uses.
#import "RDLTablixStructure.h"
#import "RDLEditor.h"
#import "RDLItemFactory.h"
#import "RDLPlainTextEdit.h"
#import "RDLSortEditor.h"
#import "RDLVariablesEditor.h"
#import "RDLChange.h"
#import "RDLKit.h"
#import "RDLDocument.h"
#import "RDLRichTextCodec.h"

// The undo step an edit is recorded in.
extern NSString *const kRDLEditActionName;

BOOL RDLValuesEqual(id a, id b);
NSMutableArray *RDLContainerIn(NSMutableArray *items, RDLItem *target);
void RDLRenameDataSetInItems(NSArray *items, NSString *from, NSString *to);

@interface RDLEditor () {
@package
  NSInteger _groupDepth;
  // A burst of edits nobody is told about until it ends, and the last change
  // made during it.
  NSInteger _coalescingDepth;
  RDLChange *_heldChange;
  // Property keys already inverted during the open group, so a drag records
  // one inverse instead of one per mouse-moved event.
  NSMutableSet *_groupRegistered;
  // Whether the open group has reached the undo manager yet, and the name it
  // will have when it does. It reaches it with its first inverse: a group in
  // which nothing changed -- a field applied twice, the second time with what
  // it already had -- would otherwise be an empty step at the top of the
  // stack, and Command-Z would undo nothing.
  BOOL _groupOpened;
  NSString *_groupName;
  // Report items a tablix restore took out of a tablix, by name, for a later
  // restore to put back (see -restoreStructureOfTablix:fromXML:).
  NSMutableDictionary<NSString *, RDLItem *> *_retiredItems;
}
@end

// The editor's own methods that one part calls in another.
@interface RDLEditor (RDLEditorInternal)
- (NSUndoManager *)undo;
- (RDLEditor *)undoProxy;
- (BOOL)hasRegisteredInverseFor:(id)object token:(NSString *)token;
- (BOOL)shouldRegisterInverseFor:(id)object token:(NSString *)token;
- (void)noteChange:(RDLChange *)change;
- (void)restoreReportFromSource:(NSString *)source;
- (void)takeReport:(RDLReport *)report undoingTo:(NSString *)before action:(NSString *)action;
- (void)replaceValueAtSite:(RDLReferenceSite *)site with:(id)value;
- (void)fitBodyWidth;
- (BOOL)changeStructureOfTablix:(RDLTablix *)tablix action:(NSString *)action change:(BOOL (^)(void))change;
- (void)setItem:(RDLItem *)item inCellAtRow:(NSUInteger)row column:(NSUInteger)column corner:(BOOL)corner ofTablix:(RDLTablix *)tablix;
- (BOOL)changeChart:(RDLChart *)chart action:(NSString *)action change:(void (^)(void))change;
- (void)restoreChart:(RDLChart *)chart fromXML:(NSString *)xml;
- (void)restoreStructureOfTablix:(RDLTablix *)tablix fromXML:(NSString *)xml;
@end
