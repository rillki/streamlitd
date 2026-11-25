# Getting started

## 1. Install the toolchain

streamlitd needs a D compiler and dub (the D package manager/build tool). Two compilers work:

- **LDC ≥ 1.36**, recommended: optimized, faster binaries. Tested with LDC 1.36 (D frontend 2.106).
- **DMD ≥ 2.106**, the reference compiler: much faster builds, handy while developing. Tested with DMD 2.114.

gdc is not supported: the gdc 13 shipped with Ubuntu 24.04 is too old for vibe.d (and the gdc from
`install.sh` is from 2013).

| OS | Install |
|---|---|
| Ubuntu / Debian | `sudo apt install ldc dub libssl-dev zlib1g-dev` |
| Fedora | `sudo dnf install ldc dub openssl-devel zlib-devel` |
| macOS | `brew install ldc dub` |
| Windows / other | the installer at <https://dlang.org/download.html> (LDC or DMD), or `curl -fsS https://dlang.org/install.sh \| bash -s ldc` (or `-s dmd`) |

`install.sh` puts the compiler in `~/dlang/`; run `source ~/dlang/<compiler>/activate` in each new
shell (it also sets `DC`).

> **Always pass `--compiler=ldc2` (or `--compiler=dmd`)** to dub, or set `DC`. On some systems dub
> picks `gdc` by default, which is too old for vibe.d. The examples in these docs use `ldc2`.

## 2. Create a project

streamlitd is on the [dub registry](https://code.dlang.org/packages/streamlitd):

```sh
dub init -n myapp        # a new executable project: dub.json and source/app.d
cd myapp
dub add streamlitd       # adds the latest release to dub.json ("streamlitd": "~>X.Y.Z")
```

`-n` takes dub's defaults without asking questions. dub downloads streamlitd and vibe.d on the first
build.

To work on streamlitd itself, use a local checkout instead: `"streamlitd": { "path": "../streamlitd" }`
in `dub.json`, or register the checkout once with `dub add-local ../streamlitd`.

## 3. Write your first app

Replace the generated `source/app.d` with:

<!-- compile -->
```d
import streamlitd;
import std.conv : to;

void app(St st)
{
    st.title("Hello, streamlitd");
    st.write("This is **markdown**, rendered in the browser.");

    auto name = st.textInput("Your name", "World");
    auto times = st.slider("Times", 1, 10, 3);

    if (st.button("Greet", type: "primary"))
        st.success("Hello " ~ name ~ "! (" ~ times.to!string ~ "×)");

    with (st.sidebar)
    {
        header("Sidebar");
        auto mood = selectbox("Mood", ["😀 happy", "😐 neutral", "😢 sad"]);
        write("You feel", mood);
    }
}

mixin StreamlitMain!app;   // generates main(); parses --port, --host, ...
```

## 4. Run it

```sh
dub run --compiler=ldc2
```

```
  You can now view your streamlitd app in your browser.

  Local URL: http://localhost:8501/
  Listening on all network interfaces, port 8501
```

Open the URL. Type a name, move the slider, click **Greet**. Every interaction **reruns `app`
from the top**, and the page updates with the new output. That is the whole programming model.
[Core concepts](concepts.md) explains it in detail.

![hello app](images/hello.png)

## 5. Useful flags

Arguments after `--` go to your app:

```sh
dub run --compiler=ldc2 -- --port 8080 --design terminal --color-scheme ocean
./myapp --help            # all options
```

| Flag | Meaning |
|---|---|
| `--port`, `-p` | port (default 8501) |
| `--host` | bind address (default `0.0.0.0`) |
| `--design`, `--color-scheme`, `--theme-mode` | design style (terminal, retro, win95, xp, …), color scheme and `auto`/`light`/`dark` |
| `--base-url-path` | serve under a prefix such as `/myapp` |
| `--script-threads` | worker threads for scripts (`-1` = CPU cores, `0` = single-threaded) |
| `--quiet`, `-q` | no startup banner |

These are the common ones; the full list is in [Configuration](configuration.md#command-line-flags).

## 6. Project layout

```
myapp/
├── dub.json
├── source/app.d              # your app (split it into modules as it grows: see examples.md)
├── data/                     # files your app reads (paths are relative to the working directory)
└── .streamlitd/
    ├── config.toml           # optional settings (port, theme, ...)
    └── secrets.toml          # optional secrets; never commit this file
```

## 7. Editor support

- **VS Code:** the *code-d* extension (completion, go-to-definition, dub integration).
- **IntelliJ:** the *Intellij-DLanguage* plugin.
- The [API reference](api-reference.md) lists every function with its parameters. Most optional
  parameters are named, as in Python: `st.slider("x", 0, 10, 5, step: 2, key: "s")`.

## Next

- Build a real dashboard in the [tutorial](tutorial.md).
- Read a larger app: [Example apps](examples.md) shows five, and how to split an app into modules.
- Coming from Python? Keep the [cheat sheet](cheatsheet.md) open.
- Ship it: [Deployment](deployment.md) and [Docker](docker.md).
