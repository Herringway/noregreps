module noregreps.util;

import std.algorithm.iteration;
import std.array;
import std.file;
import std.stdio;

import glob : glob;

File trustedStdin() @trusted => stdin;
auto getFileLists(string[] strs, bool recursive) @safe {
	static struct Result {
		private string[] strs;
		private string[] expanded;
		bool recursive;
		bool empty() const @safe pure => !(strs.length + expanded.length);
		File front() const @safe => File(expanded[0], "r");
		void popFront() @trusted {
			if (empty) {
				return;
			}
			do {
				if (expanded.length) {
					expanded = expanded[1 .. $];
				}
				if ((expanded == []) && strs.length) {
					const nextStr = strs[0];
					strs = strs[1 .. $];
					if (nextStr == ".") {
						expanded = ["."];
					} else {
						expanded = glob(nextStr);
					}
				}
			} while (!recursive && expanded.length && expanded[0].isDir);
			if (recursive && expanded.length && expanded[0].isDir) {
				expanded = dirEntries(expanded[0], SpanMode.depth).filter!(x => x.isFile).map!(file => file.name).array ~ expanded[1 .. $];
			}
		}
		this(string[] strs, bool recursive) {
			this.strs = strs;
			this.recursive = recursive;
			popFront();
		}
	}
	return Result(strs, recursive);
}

@safe unittest {
import std.algorithm.comparison : equal;
import std.algorithm.sorting : sort;
import std.path : asNormalizedPath, buildPath;
import std.range : only;
	mkdirRecurse("test");
	scope(exit) {
		rmdirRecurse("test");
	}
	assert(getFileLists([], false).empty);
	assert(getFileLists([], true).empty);
	assert(getFileLists(["test"], false).empty);
	assert(getFileLists(["test"], true).empty);
	mkdirRecurse("test/empty");
	assert(getFileLists(["test"], false).empty);
	assert(getFileLists(["test"], true).empty);
	File("test/file1", "w").write("");
	assert(getFileLists(["test"], false).empty);
	assert(getFileLists(["test"], true).map!(x => x.name.asNormalizedPath.array).equal(only(buildPath("test", "file1"))));
	File("test/file2", "w").write("");
	assert(getFileLists(["test"], true).map!(x => x.name.asNormalizedPath.array).equal(only(buildPath("test", "file1"), buildPath("test", "file2"))));
	assert(getFileLists(["test/*1*"], false).map!(x => x.name.asNormalizedPath.array).equal(only(buildPath("test", "file1"))));
	assert(getFileLists(["test/*1*"], true).map!(x => x.name.asNormalizedPath.array).equal(only(buildPath("test", "file1"))));
	mkdirRecurse("test/dir2");
	File("test/dir2/file", "w").write("");
	assert(getFileLists(["test"], true).map!(x => x.name.asNormalizedPath.array).array.sort.equal(only(buildPath("test", "dir2", "file"), buildPath("test", "file1"), buildPath("test", "file2"))));
}

string getFilename(return ref File file) @safe {
	if (file == trustedStdin) {
		return "(standard input)";
	} else {
		return file.name;
	}
}
