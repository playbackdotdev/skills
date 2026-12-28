# Adding PlaybackKit to an `.xcodeproj` by hand

If the user would rather do it, it's **File › Add Package Dependencies** in Xcode, with
`https://github.com/playbackdotdev/PlaybackKit`, adding PlaybackKit to the app target.

To do it for them, edit `project.pbxproj`. Ask them to close the project in Xcode first, or it may
write over the change. Keep a copy to go back to.

Every object has an id of 24 characters from 0-9 and A-F. Make five that aren't in the file yet:

```bash
for i in 1 2 3 4 5; do openssl rand -hex 12 | tr a-f A-F; done
```

Below they're `REF`, `PRODUCT`, `BUILD`, and for step 4 `FILE` and `RESOURCE`.

1. **The package**, beside the other sections, which are in alphabetical order. If a section is
   already there, add only the entry:

   ```
   /* Begin XCRemoteSwiftPackageReference section */
   		REF /* XCRemoteSwiftPackageReference "PlaybackKit" */ = {
   			isa = XCRemoteSwiftPackageReference;
   			repositoryURL = "https://github.com/playbackdotdev/PlaybackKit";
   			requirement = {
   				kind = upToNextMajorVersion;
   				minimumVersion = 0.2.0;
   			};
   		};
   /* End XCRemoteSwiftPackageReference section */

   /* Begin XCSwiftPackageProductDependency section */
   		PRODUCT /* PlaybackKit */ = {
   			isa = XCSwiftPackageProductDependency;
   			package = REF /* XCRemoteSwiftPackageReference "PlaybackKit" */;
   			productName = PlaybackKit;
   		};
   /* End XCSwiftPackageProductDependency section */
   ```

2. **Link it:** in `PBXBuildFile`,
   `BUILD /* PlaybackKit in Frameworks */ = {isa = PBXBuildFile; productRef = PRODUCT /* PlaybackKit */; };`
   and `BUILD /* PlaybackKit in Frameworks */,` in the `files` of the app target's
   `PBXFrameworksBuildPhase`. If the target has no such phase, add one and list it in the target's
   `buildPhases`.

3. **Point at it:** `packageReferences = (REF /* … */, );` in the `PBXProject`, and
   `packageProductDependencies = (PRODUCT /* PlaybackKit */, );` in the app's `PBXNativeTarget`. Add to
   the lists if they're there.

4. **`Playback.plist`:** where the app's folder is a `PBXFileSystemSynchronizedRootGroup` (new projects
   since Xcode 16), a file put in the folder is in the target already. Otherwise add a
   `PBXFileReference` (`FILE`), list it in the folder's `PBXGroup`, add a `PBXBuildFile` (`RESOURCE`,
   with `fileRef = FILE`) and list that in the target's `PBXResourcesBuildPhase`.

Then check it, and look at what changed with `git diff`:

```bash
plutil -lint App.xcodeproj/project.pbxproj
xcodebuild -resolvePackageDependencies -project App.xcodeproj -scheme App
```

If either fails, put the copy back and ask the user to add the package in Xcode, which takes a minute.
