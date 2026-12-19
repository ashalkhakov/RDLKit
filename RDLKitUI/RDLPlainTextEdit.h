/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Carries a plain-text edit of a rich text box into its runs, keeping their styles.
#import <Foundation/Foundation.h>
#import "RDLKit.h"

// Exported where RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

// Paragraphs one per line, runs concatenated.
RDLKITUI_EXPORT NSString *RDLTextOfParagraphs(NSArray<RDLParagraph *> *paragraphs);

// Returns new objects (the originals are undo's). Text typed after an expression run goes to a literal run.
// nil when oldText isn't the paragraphs' text or newText adds a line break.
RDLKITUI_EXPORT NSMutableArray<RDLParagraph *> *RDLParagraphsEditedAsText(NSArray<RDLParagraph *> *paragraphs,
                                                                           NSString *oldText,
                                                                           NSString *newText);
