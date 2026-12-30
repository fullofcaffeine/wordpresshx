const fs = require("node:fs");
const { createRequire } = require("node:module");
const path = require("node:path");

const projectRequire = createRequire(path.join(process.cwd(), "package.json"));
const defaultConfiguration = projectRequire(
  "@wordpress/scripts/config/webpack.config"
);
const DependencyExtractionWebpackPlugin = projectRequire(
  "@wordpress/dependency-extraction-webpack-plugin"
);
// The folder that the bundler is installed in: this one in a checkout, and one
// in the user's cache folder for a wphx from npm (InstalledTools.hx).
const bundlerFolder = path.resolve(projectRequire.resolve("@wordpress/scripts/package.json"), "../../../..");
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
  for (const start of [process.cwd(), bundlerFolder]) {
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

// A build by wphx names the project that it bundles and the file for the report
// below. The bundled folder then holds, beside the TSX that Genes wrote:
//
// - project-sources: the project's own TypeScript files, by their paths from
//   the project root (ProjectTypeScript.hx);
// - project-packages: links to the npm packages that the project's
//   package.json names under "dependencies" (ProjectPackages.hx).
//
// The bundled code finds an import that is no relative path only in these two,
// and a package of the project finds one in the project's node_modules. So no
// package that is installed for the bundler can end up in a plugin. Babel's
// output imports Babel's helpers by the path of their folder (adaptBabelUse),
// so no import by a name finds those either.
const projectSources = path.join(process.cwd(), "project-sources");
const projectPackages = path.join(process.cwd(), "project-packages");
const project = process.env.WPHX_PROJECT_ROOT && {
  report: process.env.WPHX_PACKAGE_REPORT,
  root: fs.realpathSync(process.env.WPHX_PROJECT_ROOT),
  helpers: path.dirname(projectRequire.resolve("@babel/runtime/package.json")),
};

function isBelow(folder, file) {
  return typeof file === "string" && `${file}${path.sep}`.startsWith(folder + path.sep);
}

// The file or folder that a module stands for, as the resolver found it: the
// module's own `resource` can have a query, and marks a `#` in the path. A
// context module (require.context, import(`./${name}`)) stands for a folder,
// and a script of WordPress or a `data:` address for none.
function fileOf(module) {
  const found = [].concat(module?.resourceResolveData?.path ?? module?.options?.resource ?? []);
  return found.length === 1 ? found[0] : undefined;
}

// Writes what wphx must know about the npm packages in a bundle, as a JSON
// list, also when the build fails. ProjectPackages.hx judges it. An entry has:
//
// - kind: "bundled" (a package that is in the bundle), "script" (a package
//   imports a script of WordPress), or a problem: "missing" (the import leads
//   to no file, or stops as below), "refused" (to a file that is not of the
//   project or its packages), "unreadable" (a file of a package is not
//   JavaScript or JSON), "asset" (a file that would be published beside the
//   script), "chunk" (code that would be loaded later) or "url" (code with
//   import.meta.url, for which webpack writes the path on this machine).
//   "helper" stands for Babel's own code from @babel/runtime in the bundle;
// - importer: the folder of the package that has the import, from the project
//   root, or "" for the project's own code; request: what it imports;
// - target: the folder of the package that the entry is about, or "";
// - detail: the file or the error;
// - from, entry: the file of the bundled folder, and its import, through which
//   the project's own code came to the package.
class ProjectPackageReport {
  apply(compiler) {
    const name = "WordPressHxProjectPackages";
    const entries = new Map();
    const places = new Map();
    // Where a module is from: "" for the project's own code, the folder of its
    // package from the project root, or null for every other place. A
    // node_modules folder inside a package can hold code that is no package.
    const placeOf = (module) => {
      const file = fileOf(module);
      if (!places.has(file)) {
        const parts = isBelow(project.root, file) ? path.relative(project.root, file).split(path.sep) : [];
        const folders = parts.flatMap((part, at) =>
          part === "node_modules" ? [parts.slice(0, at + (parts[at + 1]?.startsWith("@") ? 3 : 2)).join("/")] : []
        );
        const found = parts[0] === "node_modules" &&
          folders.findLast((folder) => fs.existsSync(path.join(project.root, folder, "package.json")));
        places.set(file, isBelow(process.cwd(), file) ? "" : found || null);
      }
      return places.get(file);
    };
    // Whether the module `importer` may have `module` from its import `request`.
    const allowed = (importer, module, request) => {
      if (module.externalType !== undefined || /^ignored(?:\||$)/.test(module.identifier())) {
        return true;
      }
      const from = placeOf(importer);
      const to = placeOf(module);
      if (isBelow(project.helpers, fileOf(module))) {
        return isBelow(project.helpers, fileOf(importer)) || request.startsWith(project.helpers);
      }
      if (to) {
        return true;
      }
      const inSources = isBelow(projectSources, fileOf(importer));
      if (from === "" && to === "") {
        return !inSources || isBelow(projectSources, fileOf(module));
      }
      // The entry; and a JavaScript file of this machine that Haxe code names
      // by its path (TypeScriptFiles.hx), with what that file imports.
      return from === null || (from === "" && !inSources && path.isAbsolute(request.split("!").pop()));
    };
    compiler.hooks.thisCompilation.tap(name, (compilation, { normalModuleFactory, contextModuleFactory }) => {
      const { moduleGraph } = compilation;
      const checked = new Set();
      const imports = new Map();
      const later = new Map();
      // What an import names; one with a variable, such as require("../" + name), has it in userRequest.
      const named = (dependency) => dependency?.request ?? dependency?.userRequest ?? "";
      const requestOf = (importer, module) =>
        [...moduleGraph.getIncomingConnections(module)]
          .filter(({ originModule }) => originModule === importer)
          .map(({ dependency }) => named(dependency))
          .find((request) => request !== "") ?? "";
      // The import that first led to `module` from outside of `place`: the
      // module that has it, and what it names.
      const importOf = (module, place) => {
        let [importer, request] = imports.get(module) ?? [undefined, ""];
        while (importer && placeOf(importer) === place && imports.has(importer)) {
          [importer, request] = imports.get(importer);
        }
        return [importer, request];
      };
      const add = (kind, importer, request, target, detail) => {
        // The import in the project's own code that first led to `importer`.
        let [from, entry] = [importer, request];
        while (placeOf(from) !== "" && imports.has(from)) {
          [from, entry] = imports.get(from);
        }
        const value = {
          kind, importer: placeOf(importer) ?? "", request, target: placeOf(target) ?? "", detail,
          from: path.relative(process.cwd(), fileOf(from) ?? "").split(path.sep).join("/"), entry,
        };
        entries.set(JSON.stringify(value), value);
      };
      const detailOf = (module) => path.relative(path.join(project.root, "node_modules"), fileOf(module)).split(path.sep).join("/");

      // No program of a package runs during the build. A loader is one, so an
      // import through a loader (`!!./loader.js!./file`) stops before webpack
      // looks for it. Our own loaders are kept from the files in the project's
      // node_modules (adaptProjectRules), because PostCSS, for example, runs
      // the configuration beside a file. So a package's import of anything
      // else, such as `file:` or `data:`, stops before webpack reads it.
      const packages = path.join(project.root, "node_modules");
      const stopAt = (stops) => (data) => {
        if (stops(data)) {
          throw new Error(`Can't resolve '${data.request}'`);
        }
      };
      const throughLoader = stopAt(({ context, request }) => request.includes("!") && (isBelow(packages, context) || isBelow(projectSources, context)));
      normalModuleFactory.hooks.beforeResolve.tap(name, throughLoader);
      contextModuleFactory.hooks.beforeResolve.tap(name, throughLoader);
      normalModuleFactory.hooks.afterResolve.tap(
        name,
        stopAt(({ context, createData }) => isBelow(packages, context) && !isBelow(packages, createData.resourceResolveData?.path))
      );
      contextModuleFactory.hooks.afterResolve.tap(
        name,
        stopAt(({ context, resource }) => isBelow(packages, context) && ![].concat(resource).every((folder) => isBelow(packages, folder)))
      );

      // Before webpack drops unused modules and joins the others.
      compilation.hooks.finishModules.tap(name, (modules) => {
        for (const module of modules) {
          const importer = moduleGraph.getIssuer(module);
          if (importer) {
            imports.set(module, [importer, requestOf(importer, module)]);
          }
          for (const block of module.blocks) {
            later.set(block, module);
          }
        }
        for (const module of modules) {
          const refused = [...moduleGraph.getIncomingConnections(module)].filter(({ originModule: importer, dependency }) => {
            const request = named(dependency);
            if (module.externalType !== undefined && placeOf(importer)) {
              add("script", importer, request, undefined, "");
            }
            if (importer === module || allowed(importer, module, request)) {
              return false;
            }
            add("refused", importer, request, undefined, "");
            return true;
          });
          if (refused.length === 0) {
            checked.add(module);
          }
          if (placeOf(module)) {
            for (const error of module.getErrors() ?? []) {
              add("unreadable", module, "", module, `${detailOf(module)}: ${String(error.message).split("\n")[0]}`);
            }
          }
        }
        for (const error of compilation.errors) {
          const missing = /Can't resolve '([^']+)'/.exec(String(error.message));
          if (error.name === "ModuleNotFoundError" && missing) {
            add("missing", error.module, missing[1], undefined, "");
          }
        }
      });

      // webpack makes a module's id from its path from the bundled folder, which
      // is a temporary one, so each build would give a package other ids.
      compilation.hooks.beforeModuleIds.tap(name, (modules) => {
        const { chunkGraph } = compilation;
        const used = new Set();
        for (const module of modules) {
          const file = module.rootModule ?? module;
          if (placeOf(file) && chunkGraph.getModuleId(module) === null && chunkGraph.getNumberOfModuleChunks(module) > 0) {
            let id = detailOf(file);
            while (used.has(id)) {
              id += "'";
            }
            used.add(id);
            chunkGraph.setModuleId(module, id);
          }
        }
      });

      compilation.hooks.afterSeal.tap(name, () => {
        for (const chunk of compilation.chunks) {
          for (const part of compilation.chunkGraph.getChunkModulesIterable(chunk)) {
            // A module that webpack made of several has them in `modules`.
            for (const module of part.modules ?? [part]) {
              const place = placeOf(module);
              const [importer, request] = importOf(module, place);
              // Whatever is in the bundle was looked at above, or is webpack's own code.
              if (!checked.has(module) && module.type !== "runtime") {
                add("refused", importer, request, undefined, "");
              }
              // What came through a refused import, such as each file of a folder, needs no entry of its own.
              if (place && (!importer || checked.has(importer))) {
                add("bundled", importer, request, module, "");
              }
              if (isBelow(project.helpers, fileOf(module))) {
                add("helper", undefined, "", undefined, "");
              }
              if (place && !/^(?:javascript|json)/.test(module.type)) {
                add("asset", importer, request, module, detailOf(module));
              }
              if (module.presentationalDependencies?.some(({ expression, initCode }) => /"file:\/\//.test(`${expression} ${initCode}`))) {
                add("url", module, "import.meta.url", module, "");
              }
            }
          }
        }
        for (const group of compilation.chunkGroups) {
          for (const block of group.isInitial() ? [] : group.blocksIterable) {
            add("chunk", later.get(block), named(block.dependencies[0]), undefined, "");
          }
        }
      });
    });
    compiler.hooks.done.tap(name, () => {
      fs.writeFileSync(project.report, JSON.stringify([...entries.values()]));
    });
  }
}

// A comment such as /* webpackMode: "eager" */ tells webpack how to bundle an
// import. webpack reads the comment by running it as a program, in a sandbox
// of node:vm that code can leave. So webpack gets only the comments that are
// lists of plain values: true, false, null, a number, a text without escapes,
// a list of texts, or one regular expression. For any other it gets the error
// that it makes itself for a comment that it cannot read, which is a warning.
const plainComment = (() => {
  const text = /(?:"[^"\\]*"|'[^'\\]*'|`[^`\\$]*`)/.source;
  const texts = `\\[\\s*(?:${text}\\s*(?:,\\s*${text}\\s*)*(?:,\\s*)?)?\\]`;
  const pattern = /\/(?!\*)(?:[^\\/[\r\n]|\\.|\[(?:[^\\\]\r\n]|\\.)*\])+\/[a-z]*/.source;
  const option = `webpack[A-Z][A-Za-z]+\\s*:\\s*(?:true|false|null|-?\\d+(?:\\.\\d+)?|${text}|${texts}|${pattern})\\s*`;
  return new RegExp(`^\\s*${option}(?:,\\s*${option})*(?:,\\s*)?$`);
})();

class PlainMagicComments {
  apply(compiler) {
    const name = "WordPressHxPlainMagicComments";
    compiler.hooks.normalModuleFactory.tap(name, ({ hooks }) => {
      for (const type of ["javascript/auto", "javascript/dynamic", "javascript/esm"]) {
        hooks.parser.for(type).tap(name, (parser) => {
          const read = parser.parseCommentOptions;
          parser.parseCommentOptions = (range) => {
            const comments = parser.getComments(range);
            const plain = comments.filter(({ value }) => plainComment.test(value));
            const { options, errors } = read.call(Object.create(parser, { getComments: { value: () => plain } }), range);
            const unread = comments
              .filter((comment) => !plain.includes(comment) && /\bwebpack[A-Z][A-Za-z]+:/.test(comment.value))
              .map((comment) => Object.assign(new Error("wphx reads only plain values"), { comment }));
            return unread.length === 0 ? { options, errors } : { options: options ?? {}, errors: [...(errors ?? []), ...unread] };
          };
        });
      }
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
// folders above it, above the bundler and above the project, whose packages
// the bundle may use, are left out: other programs change their entries all
// the time.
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
      const roots = [source, bundlerFolder + path.sep, ...(project ? [project.root + path.sep] : [])];
      const outside = (file) =>
        elsewhere(file) &&
        !roots.some((folder) => folder.startsWith(file.endsWith(path.sep) ? file : file + path.sep));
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
        ...(project
          ? [() => ({ pre: (file) => file.set("runtimeHelpersModuleName", project.helpers) })]
          : []),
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

// Where the bundled code and the project's packages find what they import. A
// package's files go through no loader: it ships JavaScript, and a loader such
// as PostCSS would run the package's own configuration. Some packages also ship
// the TypeScript beside it, so JavaScript comes first in both.
function adaptProjectRules(rules) {
  if (!project) {
    return rules;
  }
  const packages = path.join(project.root, "node_modules") + path.sep;
  return [
    ...rules.map((rule) => ({ ...rule, exclude: [].concat(rule.exclude ?? [], packages) })),
    {
      include: process.cwd() + path.sep,
      exclude: path.join(process.cwd(), "node_modules") + path.sep,
      resolve: { modules: [projectSources, projectPackages], extensions: [".jsx", ".js", ".json", ".ts", ".tsx"] },
    },
    { include: packages, resolve: { modules: ["node_modules"], extensions: [".js", ".json"] } },
  ];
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

// Each generated BlockView module starts one block. All entries belong to one
// compilation so shared modules initialize once, even on a page showing both
// blocks. WordPress loads the shared chunk through block.json, never an async
// webpack request. Keep the chunk queue private to this plugin.
function blockViews(configuration, plan) {
  const [slug, ...names] = plan.split(",");
  if (!/^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(slug) || names.length < 2 || new Set(names).size !== names.length ||
      !names.every((name) => /^block-[a-z][a-z0-9-]*$/.test(name))) {
    throw new Error("Invalid block view entry list");
  }
  return {
    ...configuration,
    // WordPress's dependency extractor uses the compilation name as the
    // handle prefix for every initial chunk when runtimeChunk is enabled.
    name: "wphx-" + slug + "-view-",
    entry: Object.fromEntries(names.map((name, index) => [name, "./wordpresshx/BlockView" + index + ".tsx"])),
    output: { ...configuration.output, chunkLoadingGlobal: "wphxViews_" + slug.replaceAll("-", "_") },
    optimization: {
      ...configuration.optimization,
      runtimeChunk: { name: "shared" },
      splitChunks: {
        cacheGroups: {
          default: false,
          defaultVendors: false,
          shared: { name: "shared", chunks: "initial", minChunks: 2, enforce: true },
        },
      },
    },
  };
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
    module: {
      ...configuration.module,
      rules: adaptProjectRules(
        (configuration.module?.rules || []).map((rule) => adaptRule(rule, state))
      ),
    },
    plugins: [
      ...plugins.map((plugin) =>
        plugin === original
          ? new DependencyExtractionWebpackPlugin({ externalizedReport: true })
          : plugin
      ),
      new PlainMagicComments(),
      project ? new ProjectPackageReport() : new MissingBuildPackageReport(),
      ...(inputList ? [new WordPressHxBundleInputs(inputList)] : []),
    ],
  };
  if (state.babelLoaders !== 1) {
    throw new Error(
      `SDK-033 expected exactly one official Babel loader; found ${state.babelLoaders}`
    );
  }
  return project && process.env.WPHX_BLOCK_VIEWS ? blockViews(adapted, process.env.WPHX_BLOCK_VIEWS) : adapted;
}

module.exports = Array.isArray(defaultConfiguration)
  ? defaultConfiguration.map((configuration) => enableExternalizedReport(configuration))
  : enableExternalizedReport(defaultConfiguration, process.env.WPHX_BUNDLE_INPUTS);
