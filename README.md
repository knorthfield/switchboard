# Switchboard

A native macOS team chat and video meeting app on Matrix and LiveKit. The brief is `docs/SPEC.md`.
Progress is in `PROGRESS.md`.

## Build

Needs Apple Silicon, Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
echo 'DEVELOPMENT_TEAM = <your team ID>' > Local.xcconfig
./test.sh
```

`project.yml` is the source of truth. The `.xcodeproj` is generated and is not in git.

## Licence

MIT. See `LICENSE`.
