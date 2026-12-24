const { createRequire } = require("node:module");
const path = require("node:path");

const projectRequire = createRequire(path.join(process.cwd(), "package.json"));
const defaultConfiguration = projectRequire(
  "@wordpress/scripts/config/webpack.config"
);
const DependencyExtractionWebpackPlugin = projectRequire(
  "@wordpress/dependency-extraction-webpack-plugin"
);
const transformTypeScript = projectRequire.resolve(
  "@babel/plugin-transform-typescript"
);

// wphx installs this directory with `npm ci --omit=dev`, so only the packages
// under "dependencies" in its package.json are there. Webpack loads most
// WordPress packages from WordPress itself, but bundles any other package the
// generated code imports; such a package must be under "dependencies". When it
// is not installed, add an error that names it and says where it belongs. (A
// missing file inside an installed package keeps only webpack's own error.)
function importedPackageName(request) {
  if (/^[./]/.test(request) || /^[A-Za-z][A-Za-z0-9+.-]*:/.test(request) || request.includes("!")) {
    return null;
  }
  const segments = request.split("/");
  return request.startsWith("@") ? segments.slice(0, 2).join("/") : segments[0];
}

// Whether node_modules/<name>/package.json exists in the project or tooling
// directory or above them, where Node and webpack look for packages.
function isInstalled(name) {
  const fs = require("node:fs");
  for (const start of [process.cwd(), __dirname]) {
    let directory = path.resolve(start);
    while (true) {
      if (fs.existsSync(path.join(directory, "node_modules", name, "package.json"))) {
        return true;
      }
      const parent = path.dirname(directory);
      if (parent === directory) {
        break;
      }
      directory = parent;
    }
  }
  return false;
}

function missingPackageAdvice(name) {
  const manifestPath = path.join(__dirname, "package.json");
  const manifest = JSON.parse(require("node:fs").readFileSync(manifestPath, "utf8"));
  const where = Object.hasOwn(manifest.devDependencies || {}, name)
    ? `move "${name}" from "devDependencies" to "dependencies"`
    : `add "${name}" to "dependencies"`;
  return (
    `WordPressHx build tooling: the bundle imports "${name}", which is not installed. ` +
    `wphx installs packages/gutenberg/build-tooling with npm ci --omit=dev, so a package ` +
    `that webpack bundles instead of loading it from WordPress must be under "dependencies": ` +
    `${where} in packages/gutenberg/build-tooling/package.json, update its package-lock.json ` +
    `with npm 10.9.2, then run bash packages/gutenberg/scripts/install-build-tooling.sh.`
  );
}

// The project's own TypeScript files, which wphx copies below this folder of
// the bundled one by their paths from the project root (ProjectTypeScript.hx).
// An import such as "src/typed/news/editor/StarRating.tsx" is looked up there.
const projectSources = path.join(process.cwd(), "project-sources");

function inProjectSources(file) {
  return typeof file === "string" && `${file}${path.sep}`.startsWith(projectSources + path.sep);
}

// A project's TypeScript file may load only the project's own files and what
// WordPress loads (webpack's externals). Any other request would bundle a
// package that is installed for the bundler, so it is an error, however the
// file asks: an import, a dynamic import, require, require.context or a
// loader. TypeScript refuses most of them earlier, but not one after
// `@ts-ignore` or with a declared `require`. wphx reads these errors
// (ProjectTypeScript.refusedImports). Babel adds the @babel/runtime imports.
class ProjectImportReport {
  apply(compiler) {
    const name = "WordPressHxProjectImports";
    compiler.hooks.thisCompilation.tap(name, (compilation) => {
      const refuse = (file, request) => {
        const from = path.relative(projectSources, file).split(path.sep).join("/");
        compilation.errors.push(
          new compiler.webpack.WebpackError(`wphx-project-import ${JSON.stringify([from, request])}`)
        );
      };
      compilation.hooks.finishModules.tap(name, (modules) => {
        for (const module of modules) {
          // A context module (require.context, import(`./${name}`)) stands for a folder.
          const target = module.resource ?? module.options?.resource;
          if (target === undefined) {
            continue;
          }
          for (const { originModule, dependency } of compilation.moduleGraph.getIncomingConnections(module)) {
            const request = String(dependency?.request ?? target);
            if (
              inProjectSources(originModule?.resource) &&
              !request.startsWith("@babel/runtime/") &&
              (request.includes("!") || ![].concat(target).every(inProjectSources))
            ) {
              refuse(originModule.resource, request);
            }
          }
        }
        for (const error of [...compilation.errors]) {
          const match = /Can't resolve '([^']+)'/.exec(String(error.message));
          if (error.name === "ModuleNotFoundError" && match && inProjectSources(error.module?.resource)) {
            refuse(error.module.resource, match[1]);
          }
        }
      });
    });
  }
}

class MissingBuildPackageReport {
  apply(compiler) {
    compiler.hooks.afterCompile.tap("WordPressHxMissingBuildPackage", (compilation) => {
      const names = new Set();
      for (const error of compilation.errors) {
        const match =
          error && error.name === "ModuleNotFoundError"
            ? /Can't resolve '([^']+)'/.exec(String(error.message))
            : null;
        const name = match ? importedPackageName(match[1]) : null;
        if (name && !isInstalled(name)) {
          names.add(name);
        }
      }
      for (const name of names) {
        compilation.errors.push(
          new compiler.webpack.WebpackError(missingPackageAdvice(name))
        );
      }
    });
  }
}

// For wphx dev (LastEditorBundles.hx), which skips a bundle when nothing it is
// made of changed: write to the file that WPHX_BUNDLE_INPUTS names, as JSON,
// the paths outside the bundled folder that the bundle depends on:
//
// - read: the files that webpack read, with the folders on their way, the
//   files of the bundler that this process loaded, Terser (which runs in
//   worker processes, so it is loaded here), and every file of
//   @wordpress/scripts, whose launcher and .browserslistrc no module loads;
// - missing: the files that webpack looked for and did not find; a folder can
//   be at such a path.
//
// The bundled folder is the working directory; wphx compares all of it. The
// folders above it and above the bundler are left out: other programs change
// their entries all the time.
//
// It writes nothing, and wphx then keeps no bundle, when the list could not be
// complete: webpack used the names in another folder, or a loader other than
// Babel's built a module. Such a loader (SVGR, PostCSS) can look for settings
// beside its file without telling webpack.
class WordPressHxBundleInputs {
  constructor(listPath) {
    this.listPath = listPath;
  }

  apply(compiler) {
    const name = "WordPressHxBundleInputs";
    let otherLoader = false;
    compiler.hooks.compilation.tap(name, (compilation) => {
      compilation.hooks.buildModule.tap(name, (module) => {
        if ((module.loaders || []).some(({ loader }) => !isBabelLoader(loader))) {
          otherLoader = true;
        }
      });
    });
    compiler.hooks.done.tap(name, ({ compilation }) => {
      const source = process.cwd() + path.sep;
      const packages = path.join(source, "node_modules") + path.sep;
      const elsewhere = (file) => !file.startsWith(source) || file.startsWith(packages);
      const outside = (file) =>
        elsewhere(file) &&
        ![source, __dirname + path.sep].some((folder) =>
          folder.startsWith(file.endsWith(path.sep) ? file : file + path.sep)
        );
      if (otherLoader || [...compilation.contextDependencies].some(elsewhere)) {
        return;
      }
      createRequire(projectRequire.resolve("terser-webpack-plugin"))("terser");
      const scripts = path.dirname(projectRequire.resolve("@wordpress/scripts/package.json"));
      const read = new Set([
        ...compilation.fileDependencies,
        ...Object.keys(require.cache),
        ...filesBelow(scripts),
      ]);
      const missing = new Set(compilation.missingDependencies);
      require("node:fs").writeFileSync(
        this.listPath,
        JSON.stringify({
          read: [...read].filter(outside),
          missing: [...missing].filter(outside),
        })
      );
    });
  }
}

// The files of a package, without the packages installed inside it.
function filesBelow(folder) {
  return require("node:fs")
    .readdirSync(folder, { withFileTypes: true })
    .filter((entry) => entry.name !== "node_modules")
    .flatMap((entry) => {
      const file = path.join(folder, entry.name);
      return entry.isDirectory() ? filesBelow(file) : [file];
    });
}

function isBabelLoader(loader) {
  return (
    typeof loader === "string" &&
    loader.includes(`${path.sep}babel-loader${path.sep}`)
  );
}

function adaptBabelUse(use, state) {
  if (Array.isArray(use)) {
    return use.map((entry) => adaptBabelUse(entry, state));
  }
  if (!use || typeof use !== "object" || !isBabelLoader(use.loader)) {
    return use;
  }

  const options = use.options || {};
  const plugins = options.plugins || [];
  const alreadyConfigured = plugins.some((plugin) => {
    const identity = Array.isArray(plugin) ? plugin[0] : plugin;
    return identity === transformTypeScript;
  });
  if (alreadyConfigured) {
    throw new Error(
      "SDK-033 refuses to duplicate the TypeScript transform in Babel"
    );
  }
  state.babelLoaders += 1;
  return {
    ...use,
    options: {
      ...options,
      plugins: [
        ...plugins,
        [
          transformTypeScript,
          {
            allExtensions: true,
            allowDeclareFields: true,
            isTSX: true,
          },
        ],
      ],
    },
  };
}

function adaptRule(rule, state) {
  if (!rule || typeof rule !== "object") {
    return rule;
  }
  return {
    ...rule,
    ...(rule.use === undefined
      ? {}
      : { use: adaptBabelUse(rule.use, state) }),
    ...(Array.isArray(rule.rules)
      ? { rules: rule.rules.map((child) => adaptRule(child, state)) }
      : {}),
    ...(Array.isArray(rule.oneOf)
      ? { oneOf: rule.oneOf.map((child) => adaptRule(child, state)) }
      : {}),
  };
}

function normalizeEntryNames(entry) {
  if (typeof entry === "function") {
    return async (...arguments_) =>
      normalizeEntryNames(await entry(...arguments_));
  }
  if (!entry || typeof entry !== "object" || Array.isArray(entry)) {
    throw new Error("SDK-033 requires the official named-entry object");
  }
  const normalized = {};
  for (const [name, value] of Object.entries(entry)) {
    const nextName = name.replace(/\.(?:[cm]?[jt]sx?)$/, "");
    if (!nextName || Object.hasOwn(normalized, nextName)) {
      throw new Error(`SDK-033 entry-name collision after normalization: ${name}`);
    }
    normalized[nextName] = value;
  }
  return normalized;
}

function enableExternalizedReport(configuration, inputList) {
  const plugins = configuration.plugins || [];
  const matches = plugins.filter(
    (plugin) => plugin instanceof DependencyExtractionWebpackPlugin
  );
  if (matches.length !== 1) {
    throw new Error(
      `SDK-033 expected exactly one official dependency-extraction plugin; found ${matches.length}`
    );
  }
  const original = matches[0];
  const state = { babelLoaders: 0 };
  const adapted = {
    ...configuration,
    devtool: "hidden-source-map",
    entry: normalizeEntryNames(configuration.entry),
    ...(require("node:fs").existsSync(projectSources)
      ? { resolve: { ...configuration.resolve, modules: [projectSources, "node_modules"] } }
      : {}),
    module: {
      ...configuration.module,
      rules: (configuration.module?.rules || []).map((rule) =>
        adaptRule(rule, state)
      ),
    },
    plugins: [
      ...plugins.map((plugin) =>
        plugin === original
          ? new DependencyExtractionWebpackPlugin({ externalizedReport: true })
          : plugin
      ),
      new MissingBuildPackageReport(),
      new ProjectImportReport(),
      ...(inputList ? [new WordPressHxBundleInputs(inputList)] : []),
    ],
  };
  if (state.babelLoaders !== 1) {
    throw new Error(
      `SDK-033 expected exactly one official Babel loader; found ${state.babelLoaders}`
    );
  }
  return adapted;
}

module.exports = Array.isArray(defaultConfiguration)
  ? defaultConfiguration.map((configuration) => enableExternalizedReport(configuration))
  : enableExternalizedReport(defaultConfiguration, process.env.WPHX_BUNDLE_INPUTS);
