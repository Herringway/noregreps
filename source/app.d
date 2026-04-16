import std.algorithm.iteration;
import std.file : dirEntries, isDir, SpanMode;
import std.getopt;
import std.range;
import std.regex;
import std.stdio;
import std.string;
import std.utf;
import glob : glob;

void main(string[] args) {
	try {
		MatchSettings matchSettings;
		auto helpInformation = getopt(args, config.bundling, config.caseSensitive,
			"r|recursive", "Recurse into sub-directories", &matchSettings.recursive,
			"i|ignore-case", "Case-insensitive matching", &matchSettings.insensitive,
			"l|files-with-matches", "Print only file names that have matches", &matchSettings.matchFileOnly,
		);
		if ((args.length < 2) || helpInformation.helpWanted) {
			defaultGetoptPrinter("noregreps", helpInformation.options);
			return;
		}
		matchSettings.regex = args[1];
		matchSettings.files = args[2 .. $];
		handle(matchSettings);
	} catch (Exception e) {
		stderr.writeln(e.msg);
	}
}

struct MatchSettings {
	bool recursive;
	bool matchFileOnly;
	bool insensitive;
	bool ignoreBinary;
	bool noColour;
	string regex;
	string[] files;
}

File trustedStdin() @trusted => stdin;
auto getFileLists(string[] strs, bool recursive) @trusted {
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
void handle(MatchSettings settings) @safe {
	char[] buf = new char[](4096);
	auto regex = regex(settings.regex, settings.insensitive ? "i" : "");
	auto files = only(trustedStdin).take(!settings.files.length).chain(getFileLists(settings.files, settings.recursive));
	foreach (file; files) {
		tryMatch(settings, regex, file, buf);
	}
}

bool tryMatch(MatchSettings settings, Regex!char regex, File file, ref char[] buf) @safe {
	bool result;
	bool written;
	bool binary;
	while (auto chrs = file.readln(buf)) {
		const line = stripRight(buf[0 .. chrs]);
		try {
			//validate(line);
		} catch (Exception) {
			binary = true;
		}
		if (binary && settings.ignoreBinary) {
			break;
		}
		if (auto match = line.matchFirst(regex)) {
			if (!written) {
				writeColour(10, !settings.noColour);
				write(getFilename(file));
				if (!settings.matchFileOnly) {
					write(": ");
				}
			}
			writeColour(15, !settings.noColour);
			if (settings.matchFileOnly) {
				writeln();
				return true;
			}
			result = true;
			if (written) {
				write("\t");
			}
			if (binary) {
				writeln("(binary)");
				break;
			} else {
				write(match.pre);
				writeColour(12, !settings.noColour);
				write(match.hit);
				writeColour(15, !settings.noColour);
				writeln(match.post);
			}
			written = true;
		}
	}
	return result;
}

string getFilename(return ref File file) @safe {
	if (file == trustedStdin) {
		return "(standard input)";
	} else {
		return file.name;
	}
}

void writeColour(ubyte ansi16, bool enabled) @safe {
	if (!enabled) {
		return;
	}
	writef!"\x1B[%sm"(30 + (ansi16 & 7) + !!(ansi16 & 8) * 60);
}
