/*
 *  cspaths_darwin.cpp - Standard directory paths for macOS using CoreFoundation / POSIX
 */

#include "cstypes.h"
#include "cspaths.h"
#include <CoreFoundation/CoreFoundation.h>
#include <sys/param.h>
#include <sys/stat.h>
#include <unistd.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
#include <string>

static std::string _add_app_name(std::string parent)
{
	return parent + "/" + get_application_name();
}

static std::string _add_app_id(std::string parent)
{
	return parent + "/" + get_application_identifier();
}

static std::string _get_local_data_path()
{
	static std::string local_data_dir = "";
	if (local_data_dir.empty())
	{
		const char *home = getenv("HOME");
		if (home)
			local_data_dir = _add_app_name(std::string(home) + "/Library/Application Support");
		else
			local_data_dir = _add_app_name("/Library/Application Support");
	}
	return local_data_dir;
}

/*
 * Gatekeeper App Translocation (macOS 10.12+): a quarantined .app that Finder
 * has not moved on its own is run from a random read-only mount,
 * /private/var/folders/.../AppTranslocation/<uuid>/d/Aleph One.app, holding the
 * .app and nothing else. The DMG ships an "Aleph One" FOLDER with Marathon's
 * data and Scenarios/ beside the app, so kPathDefaultData (the app's parent)
 * pointed into that empty mount until the quarantine flag was cleared.
 *
 * SecTranslocateIsTranslocatedURL / SecTranslocateCreateOriginalPathForURL
 * (Security.framework, 10.12+) map the mount back to the real location. They
 * are looked up with dlsym, never linked, so the PowerPC and Intel slices still
 * build on SDKs that predate them (10.3.9 to 10.7); there dlsym returns NULL,
 * which is fine because nothing is translocated on those OSes. CFErrorRef is
 * spelled void* for the same reason.
 *
 * Returns a new reference to the original URL, or NULL when `url` is not
 * translocated or cannot be resolved.
 */
static CFURLRef _copy_untranslocated_url(CFURLRef url)
{
	typedef Boolean (*is_t)(CFURLRef, Boolean *, void *);
	typedef CFURLRef (*orig_t)(CFURLRef, void *);
	char path[MAXPATHLEN];
	if (!CFURLGetFileSystemRepresentation(url, true, (UInt8 *)path, MAXPATHLEN) ||
	    !strstr(path, "/AppTranslocation/"))
		return NULL;
	void *sec = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY);
	if (!sec)
		return NULL;
	is_t is_translocated = (is_t)dlsym(sec, "SecTranslocateIsTranslocatedURL");
	orig_t create_original = (orig_t)dlsym(sec, "SecTranslocateCreateOriginalPathForURL");
	Boolean translocated = false;
	CFURLRef original = NULL;
	if (is_translocated && create_original && is_translocated(url, &translocated, NULL) && translocated)
		original = create_original(url, NULL);
	dlclose(sec);
	if (original && CFURLGetFileSystemRepresentation(original, true, (UInt8 *)path, MAXPATHLEN))
		fprintf(stderr, "App Translocation: resolved %s\n", path);
	return original;
}

/*
 * Still translocated (resolution failed): look in the two other places a player
 * may keep the game, else explain what to do. A CoreFoundation notice works
 * before SDL has a window, and the engine's own "missing Map/Shapes" alert
 * follows it.
 */
static void _fix_translocated_dir(std::string &dir)
{
	if (dir.find("/AppTranslocation/") == std::string::npos)
		return;
	const char *home = getenv("HOME");
	std::string cands[2] = {
		std::string(home ? home : "") + "/Library/Application Support/Aleph One",
		"/Applications/Aleph One",
	};
	struct stat st;
	for (int i = 0; i < 2; i++)
	{
		if (stat((cands[i] + "/Shapes").c_str(), &st) == 0)
		{
			fprintf(stderr, "App Translocation: using %s\n", cands[i].c_str());
			dir = cands[i];
			return;
		}
	}
	fprintf(stderr, "App Translocation: could not find the real Aleph One folder\n");
	CFUserNotificationDisplayNotice(0, kCFUserNotificationStopAlertLevel, NULL, NULL, NULL,
		CFSTR("Aleph One cannot find its game folder"),
		CFSTR("macOS is running Aleph One.app from a temporary read-only copy, so it cannot "
		      "see the Marathon files next to it.\n\nOpen the \"Aleph One\" folder and "
		      "double-click \"Fix Launch Problems.command\" once, or move the whole folder "
		      "to /Applications with the Finder, then open Aleph One.app again."),
		NULL);
}

static std::string _get_default_data_path()
{
	static std::string default_dir = "";
	if (default_dir.empty())
	{
		char parentdir[MAXPATHLEN];
		CFBundleRef bundle = CFBundleGetMainBundle();
		if (bundle)
		{
			CFURLRef url = CFBundleCopyBundleURL(bundle);
			CFURLRef real = url ? _copy_untranslocated_url(url) : NULL;
			if (real)
			{
				CFRelease(url);
				url = real;
			}
			if (url)
			{
				CFURLRef url2 = CFURLCreateCopyDeletingLastPathComponent(kCFAllocatorDefault, url);
				if (url2)
				{
					if (CFURLGetFileSystemRepresentation(url2, true, (UInt8 *)parentdir, MAXPATHLEN))
						default_dir = parentdir;
					CFRelease(url2);
				}
				CFRelease(url);
			}
		}
		_fix_translocated_dir(default_dir);
	}
	return default_dir;
}

static std::string _get_library_path()
{
	static std::string library_dir = "";
	if (library_dir.empty())
	{
		const char *home = getenv("HOME");
		if (home)
			library_dir = std::string(home) + "/Library";
		else
			library_dir = "/Library";
	}
	return library_dir;
}

std::string get_data_path(CSPathType type)
{
	std::string path = "";
	
	switch (type) {
		case kPathLocalData:
			path = _get_local_data_path();
			break;
		case kPathDefaultData:
			path = _get_default_data_path();
			break;
		case kPathLegacyData:
			break;
		case kPathBundleData: {
			CFBundleRef bundle = CFBundleGetMainBundle();
			if (bundle)
			{
				CFURLRef resUrl = CFBundleCopyResourcesDirectoryURL(bundle);
				if (resUrl)
				{
					char respath[MAXPATHLEN];
					if (CFURLGetFileSystemRepresentation(resUrl, true, (UInt8 *)respath, MAXPATHLEN))
						path = std::string(respath) + "/DataFiles";
					CFRelease(resUrl);
				}
			}
			break;
		}
		case kPathLogs:
			path = _get_library_path() + "/Logs";
			break;
		case kPathPreferences:
			path = _add_app_id(_get_library_path() + "/Preferences");
			break;
		case kPathLegacyPreferences:
			path = _get_local_data_path();
			break;
		case kPathScreenshots:
			path = _get_local_data_path() + "/Screenshots";
			break;
		case kPathSavedGames:
			path = _get_local_data_path() + "/Saved Games";
			break;
		case kPathQuickSaves:
			path = _get_local_data_path() + "/Quick Saves";
			break;
		case kPathImageCache:
			path = _get_local_data_path() + "/Image Cache";
			break;
		case kPathRecordings:
			path = _get_local_data_path() + "/Recordings";
			break;
	}
	return path;
}

std::string get_application_name()
{
	static std::string name = "";
	if (name.empty())
	{
		CFBundleRef bundle = CFBundleGetMainBundle();
		if (bundle)
		{
			CFStringRef cfName = (CFStringRef)CFBundleGetValueForInfoDictionaryKey(bundle, CFSTR("CFBundleName"));
			if (cfName)
			{
				char buf[256];
				if (CFStringGetCString(cfName, buf, sizeof(buf), kCFStringEncodingUTF8))
					name = buf;
			}
		}
		if (name.empty()) name = "AlephOne";
	}
	return name;
}

std::string get_application_identifier()
{
	static std::string ident = "";
	if (ident.empty())
	{
		CFBundleRef bundle = CFBundleGetMainBundle();
		if (bundle)
		{
			CFStringRef cfIdent = CFBundleGetIdentifier(bundle);
			if (cfIdent)
			{
				char buf[256];
				if (CFStringGetCString(cfIdent, buf, sizeof(buf), kCFStringEncodingUTF8))
					ident = buf;
			}
		}
		if (ident.empty()) ident = "org.bungie.source.AlephOne";
	}
	return ident;
}
