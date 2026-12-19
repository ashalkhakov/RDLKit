// Edits a tablix's body and hierarchies in place, keeping what the designer doesn't show.
// Each returns NO, changing nothing, when the edit would break the structure or the tablix is already inconsistent.
// Indices are the body's; undo is RDLEditor's.
#import <Foundation/Foundation.h>
#import "RDLKit.h"

typedef NS_ENUM(NSInteger, RDLTablixAxis) {
  RDLTablixAxisUnspecified = 0,
  RDLTablixAxisRows,
  RDLTablixAxisColumns,
};

// Report Builder's Add Group choices.
typedef NS_ENUM(NSInteger, RDLGroupPlacement) {
  RDLGroupPlacementUnspecified = 0,
  RDLGroupPlacementParent,
  // Inside the member, around its grouping members; header and total rows stay put.
  RDLGroupPlacementChild,
  RDLGroupPlacementBefore,
  RDLGroupPlacementAfter,
};

@interface RDLTablixStructure : NSObject

+ (RDLTablixHierarchy *)hierarchyOfTablix:(RDLTablix *)tablix axis:(RDLTablixAxis)axis;

+ (BOOL)setWidth:(CGFloat)width ofColumn:(NSUInteger)column inTablix:(RDLTablix *)tablix;
+ (BOOL)setHeight:(CGFloat)height ofRow:(NSUInteger)row inTablix:(RDLTablix *)tablix;
// In inches; the only way to resize a tablix, as its size is its columns' and rows'. Lines keep their shares.
+ (BOOL)setSize:(NSSize)size ofTablix:(RDLTablix *)tablix;

+ (BOOL)insertColumnAtIndex:(NSUInteger)index
                      width:(CGFloat)width
                   inTablix:(RDLTablix *)tablix
                     report:(RDLReport *)report;
// Not the last column, nor a group's last.
+ (BOOL)removeColumnAtIndex:(NSUInteger)index inTablix:(RDLTablix *)tablix;
// `to` counts after removal. NO when a merged cell covers either place or it would leave its group.
+ (BOOL)moveColumnAtIndex:(NSUInteger)from toIndex:(NSUInteger)to inTablix:(RDLTablix *)tablix;
+ (BOOL)insertRowAtIndex:(NSUInteger)index
                  height:(CGFloat)height
                inTablix:(RDLTablix *)tablix
                  report:(RDLReport *)report;
+ (BOOL)removeRowAtIndex:(NSUInteger)index inTablix:(RDLTablix *)tablix;

// Never merges into a group's repeated row. `apply` NO only asks.
+ (BOOL)mergeCellAtRow:(NSUInteger)row
                column:(NSUInteger)column
                 along:(RDLTablixAxis)axis
              inTablix:(RDLTablix *)tablix
                 apply:(BOOL)apply;
// nil past the corner.
+ (RDLTablixCell *)makeCornerCellAtRow:(NSUInteger)row column:(NSUInteger)column inTablix:(RDLTablix *)tablix;

+ (BOOL)splitCellAtRow:(NSUInteger)row
                column:(NSUInteger)column
              inTablix:(RDLTablix *)tablix
                report:(RDLReport *)report;

+ (BOOL)tablixHasTotalRow:(RDLTablix *)tablix;
+ (BOOL)addTotalRowToTablix:(RDLTablix *)tablix report:(RDLReport *)report;
+ (BOOL)removeTotalRowFromTablix:(RDLTablix *)tablix;

// Heading row: -1 for a crosstab, whose headings are its column groups' headers.
+ (NSInteger)headingRowOfTablix:(RDLTablix *)tablix;
+ (NSInteger)valueRowOfTablix:(RDLTablix *)tablix;
+ (NSArray<NSNumber *> *)totalRowsOfTablix:(RDLTablix *)tablix;
// nil unless the expression only reads a field.
+ (NSString *)fieldReadByExpression:(NSString *)expression;

// --- Groups ------------------------------------------------------------------
// nil, changing nothing, when the group cannot go there (e.g. inside a details group).
+ (BOOL)canAddGroupWithPlacement:(RDLGroupPlacement)placement
                        toMember:(RDLTablixMember *)member
                            axis:(RDLTablixAxis)axis
                        inTablix:(RDLTablix *)tablix;
+ (BOOL)canAddTotalBesideGroup:(RDLTablixMember *)member
                          axis:(RDLTablixAxis)axis
                      inTablix:(RDLTablix *)tablix;
+ (BOOL)canDeleteGroup:(RDLTablixMember *)member
             withLines:(BOOL)withLines
                  axis:(RDLTablixAxis)axis
              inTablix:(RDLTablix *)tablix;

+ (RDLTablixMember *)addGroupWithExpression:(NSString *)expression
                                  placement:(RDLGroupPlacement)placement
                                   toMember:(RDLTablixMember *)member
                                       axis:(RDLTablixAxis)axis
                                   inTablix:(RDLTablix *)tablix
                                     report:(RDLReport *)report;
// withLines NO: what the group held takes its place.
+ (BOOL)deleteGroup:(RDLTablixMember *)member
          withLines:(BOOL)withLines
               axis:(RDLTablixAxis)axis
           inTablix:(RDLTablix *)tablix;
+ (RDLTablixMember *)addTotalBesideGroup:(RDLTablixMember *)member
                                   after:(BOOL)after
                                    axis:(RDLTablixAxis)axis
                                inTablix:(RDLTablix *)tablix
                                  report:(RDLReport *)report;
// NO for an empty name, another scope's, or a group holding members that would group on nothing.
+ (BOOL)setName:(NSString *)name
    expressions:(NSArray<RDLValue *> *)expressions
        filters:(NSArray<RDLFilter *> *)filters
        ofGroup:(RDLTablixMember *)member
           axis:(RDLTablixAxis)axis
       inTablix:(RDLTablix *)tablix
         report:(RDLReport *)report;
// Swaps what defines each group so the outer grouping becomes inner; members and lines stay. NO for a details group.
+ (BOOL)exchangeGroup:(RDLTablixMember *)group
            withGroup:(RDLTablixMember *)other
                 axis:(RDLTablixAxis)axis
             inTablix:(RDLTablix *)tablix;

// "Sum" for =Sum(Fields!Amount.Value); `field` set when the argument reads just a field. nil otherwise.
+ (NSString *)aggregateOfExpression:(NSString *)expression field:(NSString **)field;

@end
