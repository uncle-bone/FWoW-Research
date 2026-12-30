#!/bin/bash
# every test a release needs (build.yml runs it before the build and again on what it is about to push)
set -e
python tests/run_tests.py
lua5.1 tests/collector_test.lua ForeverDB_Collector/DBCollector.lua
lua5.1 tests/collector_two_test.lua ForeverDB_Collector/DBCollector.lua
lua5.1 tests/api_test.lua slices/ForeverDB_API.lua
lua5.1 tests/bugreport_test.lua ForeverDB_Collector/BugReport.lua
lua5.1 tests/bugbutton_test.lua ForeverDB_BugButton/BugButton.lua
lua5.1 tests/lockpick_test.lua
lua5.1 tests/skillups_test.lua
lua5.1 tests/dbbuilder_test.lua
