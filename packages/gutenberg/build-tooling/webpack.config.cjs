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

// A build by wphx names the project that it bundles and the file for the report
// below. The bundled folder then holds, beside the TSX that Genes wrote:
//
// - project-sources: the project's own TypeScript files, by their paths from
//   the project root (ProjectTypeScript.hx);
// - project-packages: links to the npm packages that the project's
//   package.json names under "dependencies", and to the @babel/runtime of the
//   bundler, which Babel's output imports (ProjectPackages.hx).
//
// The bundled code finds an import that is no relative path only in these two,
// and a package of the project finds one in the project's node_modules. So no
// package that is installed for the bundler can end up in a plugin.
const projectSources = path.join(process.cwd(), "project-sources");
const projectPackages = path.join(process.cwd(), "project-packages");
const project = process.env.WPHX_PROJECT_ROOT && {
  report: process.env.WPHX_PACKAGE_REPORT,
  modules: path.join(
    require("node:fs").realpathSync(process.env.WPHX_PROJECT_ROOT),
    "node_modules"
  ),
};

function isBelow(folder, file) {
  return typeof file === "string" && `${file}${path.sep}`.startsWith(folder + path.sep);
}

// The file or folder that a module stands for; a context module (require.context,
// import(`./${name}`)) stands for a folder, and a script of WordPress for none.
function fileOf(module) {
  const resource = [].concat(module?.resource ?? module?.options?.resource ?? [])[0];
  return typeof resource === "string" ? resource.replace(/[?#].*$/, "") : undefined;
}

// Writes what wphx must know about the npm packages in a bundle, as a JSON
// list, also when the build fails. ProjectPackages.hx judges it. An entry has:
//
// - kind: "bundled" (a package that is in the bundle), "script" (a package
//   imports a script of WordPress), or a problem: "missing" (the import leads
//   to no file), "refused" (to a file that is not of the project or its
//   packages, or through a loader), "unreadable" (a file of a package is not
//   JavaScript or JSON), "asset" (a file that would be published beside the
//   script) or "chunk" (code that would be loaded later);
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
    const inPackage = (module) => isBelow(project.modules, fileOf(module));
    const folderOf = (module) => {
      if (!inPackage(module)) {
        return "";
      }
      const parts = path.relative(path.dirname(project.modules), fileOf(module)).split(path.sep);
      const at = parts.lastIndexOf("node_modules") + 1;
      return parts.slice(0, at + (parts[at].startsWith("@") ? 2 : 1)).join("/");
    };
    compiler.hooks.thisCompilation.tap(name, (compilation) => {
      const { moduleGraph } = compilation;
      const imports = new Map();
      const later = new Map();
      const requestOf = (importer, module) =>
        [...moduleGraph.getIncomingConnections(module)].find(
          ({ originModule, dependency }) => originModule === importer && dependency?.request
        )?.dependency.request ?? "";
      // The import in the project's own code that first led to `module`, or to what imports it.
      const origin = (module, request) => {
        let importer = module;
        while (inPackage(importer) && moduleGraph.getIssuer(importer)) {
          request = requestOf(moduleGraph.getIssuer(importer), importer);
          importer = moduleGraph.getIssuer(importer);
        }
        return { from: path.relative(process.cwd(), fileOf(importer) ?? "").split(path.sep).join("/"), entry: request };
      };
      const add = (kind, importer, request, target, detail) => {
        const entry = {
          kind, importer: folderOf(importer), request, target: folderOf(target), detail, ...origin(importer, request),
        };
        entries.set(JSON.stringify(entry), entry);
      };
      const detailOf = (module) => path.relative(project.modules, fileOf(module)).split(path.sep).join("/");

      // Before webpack drops unused modules and joins the others.
      compilation.hooks.finishModules.tap(name, (modules) => {
        for (const module of modules) {
          const file = fileOf(module);
          for (const { originModule: importer, dependency } of moduleGraph.getIncomingConnections(module)) {
            const request = String(dependency?.request ?? file);
            if (inPackage(importer) && module.externalType !== undefined) {
              add("script", importer, request, undefined, "");
            } else if (file !== undefined && importer !== module && (inPackage(importer) || isBelow(projectSources, fileOf(importer)))) {
              const allowed =
                inPackage(module) ||
                (!inPackage(importer) && (isBelow(projectSources, file) || request.startsWith("@babel/runtime/")));
              if (!allowed || request.includes("!")) {
                add("refused", importer, request, undefined, "");
              }
            }
          }
          for (const block of module.blocks) {
            later.set(block, module);
          }
          const importer = moduleGraph.getIssuer(module);
          if (inPackage(module) && importer) {
            imports.set(module, [importer, requestOf(importer, module)]);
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
          if (inPackage(file) && chunkGraph.getModuleId(module) === null && chunkGraph.getNumberOfModuleChunks(module) > 0) {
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
              if (!imports.has(module)) {
                continue;
              }
              const [importer, request] = imports.get(module);
              if (folderOf(importer) !== folderOf(module)) {
                add("bundled", importer, request, module, "");
              }
              if (!/^(?:javascript|json)/.test(module.type)) {
                add("asset", importer, request, module, detailOf(module));
              }
            }
          }
        }
        for (const group of compilation.chunkGroups) {
          for (const block of group.isInitial() ? [] : group.blocksIterable) {
            add("chunk", later.get(block), String(block.dependencies[0]?.request ?? ""), undefined, "");
          }
        }
      });
    });
    compiler.hooks.done.tap(name, () => {
      require("node:fs").writeFileSync(project.report, JSON.stringify([...entries.values()]));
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

// Where the bundled code and the project's packages find what they import. A
// package's files go through no loader: it ships JavaScript, and a loader such
// as PostCSS would run the package's own configuration.
function adaptProjectRules(rules) {
  if (!project) {
    return rules;
  }
  const packages = project.modules + path.sep;
  return [
    ...rules.map((rule) => ({ ...rule, exclude: [].concat(rule.exclude ?? [], packages) })),
    {
      include: process.cwd() + path.sep,
      exclude: path.join(process.cwd(), "node_modules") + path.sep,
      resolve: { modules: [projectSources, projectPackages] },
    },
    { include: packages, resolve: { modules: ["node_modules"] } },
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
      project ? new ProjectPackageReport() : new MissingBuildPackageReport(),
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
