# RDLKit's XCTest bundle (needs tools-xctest); `make run-tests` runs it.
include $(GNUSTEP_MAKEFILES)/common.make

BUNDLE_NAME = RDLKitTests
RDLKitTests_STANDARD_INSTALL = no

RDLKitTests_OBJC_FILES = \
  RDLTestSupport.m \
  RDLParserTests.m \
  RDLExpressionTests.m \
  RDLLayoutTests.m \
  RDLBackendTests.m \
  RDLBarcodeTests.m \
  RDLZPLTests.m \
  RDLImportTests.m \
  RDLDataSourceTests.m \
  RDLJSONPathTests.m \
  RDLSubreportTests.m
RDLKitTests_OBJCFLAGS += -fobjc-arc -Wall -Werror=logical-not-parentheses
RDLKitTests_INCLUDE_DIRS = -I../RDLKit -I../RDLKit/MiniVB
ADDITIONAL_LIB_DIRS += -L../RDLKit/$(GNUSTEP_OBJ_DIR)
# zlib: the colour checks read the PDF's content streams.
RDLKitTests_BUNDLE_LIBS += -lRDLKit -lXCTest -ldispatch -lz
RDLKitTests_NEEDS_GUI = yes

# SANITIZE=1: AddressSanitizer.
ifeq ($(SANITIZE),1)
ADDITIONAL_OBJCFLAGS += -fsanitize=address -fno-omit-frame-pointer -g
ADDITIONAL_LDFLAGS += -fsanitize=address
# xctest is not instrumented, so the ASan runtime is preloaded; its name depends on the architecture.
ASAN_ARCH := $(shell uname -m)
ASAN_LIB := $(shell $(CC) -print-file-name=libclang_rt.asan-$(ASAN_ARCH).so)
# handle_abort=1 symbolizes the timeout's SIGABRT.
SANITIZE_ENV := LD_PRELOAD="$(ASAN_LIB)" ASAN_OPTIONS=detect_leaks=0:abort_on_error=1:handle_abort=1
endif

# UBSAN=1: undefined-behaviour sanitizer.
ifeq ($(UBSAN),1)
ADDITIONAL_OBJCFLAGS += -fsanitize=undefined -fno-omit-frame-pointer -g
ADDITIONAL_CFLAGS += -fsanitize=undefined -fno-omit-frame-pointer -g
ADDITIONAL_LDFLAGS += -fsanitize=undefined
# Preloaded for the same reason as ASan; halt_on_error=0 reports everything in one run.
UBSAN_ARCH := $(shell uname -m)
UBSAN_LIB := $(shell $(CC) -print-file-name=libclang_rt.ubsan_standalone-$(UBSAN_ARCH).so)
SANITIZE_ENV := LD_PRELOAD="$(UBSAN_LIB)" UBSAN_OPTIONS=print_stacktrace=1:halt_on_error=0
endif

include $(GNUSTEP_MAKEFILES)/bundle.make

XCTEST ?= xctest

# Fixtures are found relative to __FILE__, so the checks run from the source tree.
.PHONY: run-tests
# A modal panel can wait forever with no window manager; the abort's backtrace shows where.
TEST_TIMEOUT ?= 600

# One check runs rdlgen (RDLGEN), which makes no application object of its own.
run-tests: all
	$(MAKE) -C ../RDLGen
	$(SANITIZE_ENV) \
	RDLGEN="$(CURDIR)/../RDLGen/$(GNUSTEP_OBJ_DIR)/rdlgen$(EXEEXT)" \
	LD_LIBRARY_PATH="$(CURDIR)/../RDLKit/$(GNUSTEP_OBJ_DIR):$$LD_LIBRARY_PATH" \
	PATH="$(CURDIR)/../RDLKit/$(GNUSTEP_OBJ_DIR):$$PATH" \
	  timeout -s ABRT $(TEST_TIMEOUT) $(XCTEST) $(BUNDLE_NAME).bundle
