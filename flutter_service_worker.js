'use strict';
const MANIFEST = 'flutter-app-manifest';
const TEMP = 'flutter-temp-cache';
const CACHE_NAME = 'flutter-app-cache';

const RESOURCES = {"flutter.js": "76f08d47ff9f5715220992f993002504",
"index.html": "37b17816d53e73602c4fa0e65cfa3171",
"/": "37b17816d53e73602c4fa0e65cfa3171",
"favicon.png": "feb1cd7faf9bd47343b7c4c6a3255f27",
"version.json": "2dea6b5fd2b2b5af5fa6f5f1f68b7a26",
"manifest.json": "c2cebeb64bf072faefc61bbbf217bd2f",
"canvaskit/skwasm_st.js": "d1326ceef381ad382ab492ba5d96f04d",
"canvaskit/skwasm.wasm": "f0dfd99007f989368db17c9abeed5a49",
"canvaskit/canvaskit.wasm": "efeeba7dcc952dae57870d4df3111fad",
"canvaskit/canvaskit.js.symbols": "68eb703b9a609baef8ee0e413b442f33",
"canvaskit/chromium/canvaskit.wasm": "64a386c87532ae52ae041d18a32a3635",
"canvaskit/chromium/canvaskit.js.symbols": "5a23598a2a8efd18ec3b60de5d28af8f",
"canvaskit/chromium/canvaskit.js": "34beda9f39eb7d992d46125ca868dc61",
"canvaskit/canvaskit.js": "86e461cf471c1640fd2b461ece4589df",
"canvaskit/skwasm.js.symbols": "80806576fa1056b43dd6d0b445b4b6f7",
"canvaskit/skwasm_st.js.symbols": "c7e7aac7cd8b612defd62b43e3050bdd",
"canvaskit/skwasm_st.wasm": "56c3973560dfcbf28ce47cebe40f3206",
"canvaskit/skwasm.js": "f2ad9363618c5f62e813740099a80e63",
"assets/AssetManifest.json": "add760e072589dc608a3ac5d50f4d3cd",
"assets/fonts/MaterialIcons-Regular.otf": "ff03517f26dd7a0e661c20f779e75afe",
"assets/AssetManifest.bin": "e246a704e7e9ebb9cfb69fab20fc52b8",
"assets/FontManifest.json": "7b2a36307916a9721811788013e65289",
"assets/NOTICES": "c3d94f9600db615073c0703d1c83f579",
"assets/supabase/migracoes/006_varios_pix.sql": "b310d815f93b23c14566cb17e429985d",
"assets/supabase/migracoes/007_fotos_aniversariantes.sql": "16a6be57d35dfc95d0a1fa0f41e91835",
"assets/supabase/migracoes/008_nivel_lider.sql": "143c464e94be1d68930e994fdadf6caa",
"assets/supabase/migracoes/005_login_por_usuario.sql": "ae6532104a62ec1b991e390ff88c5684",
"assets/assets/biblia/AMO.json": "8576fc930a03bbf67bb315dc625f8f95",
"assets/assets/biblia/ROM.json": "2bfcefeef292d4817bb2d60fe390449c",
"assets/assets/biblia/EPH.json": "362e0952c79f58ab408977e8e05e1d38",
"assets/assets/biblia/LAM.json": "c8d2aeea4776d0f25757355ebc1d217e",
"assets/assets/biblia/1JN.json": "f99269192d5fb4f341eb79d0db23b495",
"assets/assets/biblia/NEH.json": "3655e4d25e70ef23a2e45102ed72a225",
"assets/assets/biblia/1SA.json": "14fbdffcfff52e018bf25c1fd06c9957",
"assets/assets/biblia/JON.json": "3e1fff58e22b55d684da04c31d4d2bb3",
"assets/assets/biblia/3JN.json": "3b812d4098bdbb6ab13ce411c5b59f2f",
"assets/assets/biblia/ACT.json": "e6b25f3cd2c8773a93a833c3ca711a2b",
"assets/assets/biblia/MAL.json": "8be3875069ecd838043b1a9e5f89a410",
"assets/assets/biblia/EST.json": "ee74d151780491d39eb6bc34d1554e7a",
"assets/assets/biblia/1CO.json": "0283f1099047e03fffd4110a57d1c990",
"assets/assets/biblia/2CO.json": "67c185770c46fdd016893b8aa079af5f",
"assets/assets/biblia/EXO.json": "de1619beeea55025be4624ae7a083542",
"assets/assets/biblia/HOS.json": "16505b70a8371619ee0b5f3ae10e101f",
"assets/assets/biblia/PHP.json": "a6a1298e76f92dc65dbd59b88c4a53c8",
"assets/assets/biblia/GAL.json": "dbaf1c248b9201b1a366aa5253648b50",
"assets/assets/biblia/REV.json": "244490bc338ddfecb927311e06967042",
"assets/assets/biblia/TIT.json": "f03919f28b4c74b37dab397f67fbcd88",
"assets/assets/biblia/1CH.json": "43dd6ee045b12ab06c9ba28f2b1ca096",
"assets/assets/biblia/2TH.json": "bf4d04f0b72935526ef45dcad01244e0",
"assets/assets/biblia/RUT.json": "315216d1eafe1b3a8eb41b79ff13ddc9",
"assets/assets/biblia/COL.json": "21451e352db2beb34efb58ff38c51ee3",
"assets/assets/biblia/EZK.json": "697c0915406309b5d59a8621b937c8c7",
"assets/assets/biblia/JER.json": "23aaa7895a15837151b43831af8fadd4",
"assets/assets/biblia/ZEP.json": "f4c89c3cc0ca591c4fbc56f8d29c8846",
"assets/assets/biblia/MRK.json": "4c66213de75d64c31212bd7266b3efe3",
"assets/assets/biblia/JHN.json": "a80211dabe67be370e23f53de2594d96",
"assets/assets/biblia/1TI.json": "a8db3500772a7e13b8efbccc819dc7c5",
"assets/assets/biblia/DEU.json": "075990249b3dbcfc57394246b2149952",
"assets/assets/biblia/MIC.json": "96d529773fb5b0357ef9fa480607a0bd",
"assets/assets/biblia/EZR.json": "d3dc664a17258f89139c7a016a692833",
"assets/assets/biblia/LEV.json": "00d84abee20e525a524e5bbe51027dcb",
"assets/assets/biblia/2PE.json": "eecd78ff07cc5ebef57b6a29f25d0572",
"assets/assets/biblia/HEB.json": "0872ece583ccbb1f5dedfc9c84b8f8f9",
"assets/assets/biblia/JDG.json": "d131181386e819c191f325387fc77395",
"assets/assets/biblia/2KI.json": "5904536336f621db261c46dd1c6cd48d",
"assets/assets/biblia/JOB.json": "06bc8d31f118c5a9367101f0cd4b6538",
"assets/assets/biblia/JUD.json": "ec77c3ff2f1c1351c0237ea2af8a6517",
"assets/assets/biblia/HAG.json": "e4fb8662141cf1b273c43544cd2a9891",
"assets/assets/biblia/1TH.json": "2d9882fb7c3a828ea6d38423b730ae8c",
"assets/assets/biblia/SNG.json": "9b76e69d8772841992ad77d240dd0683",
"assets/assets/biblia/2CH.json": "ae708db6f292f5378c18133833ce6a15",
"assets/assets/biblia/1PE.json": "fcb8a263d9882b0bb0c11e1f0082e667",
"assets/assets/biblia/LUK.json": "c4142259ea5f895ff7fd6aaf9b904f5f",
"assets/assets/biblia/HAB.json": "693e2517abc223b256055ac3162fe6b2",
"assets/assets/biblia/JOL.json": "a1c42a70230b5f35df3b4cc19c5de0e3",
"assets/assets/biblia/JAS.json": "fd98528eea64c74d201b5faf249a02ba",
"assets/assets/biblia/NUM.json": "78c6fe8b569157e09dec201775762065",
"assets/assets/biblia/PSA.json": "3d143ad8da5065f24d6ed2f447a4fab8",
"assets/assets/biblia/2SA.json": "055b44b7ba79fe306789a2da487fc1d2",
"assets/assets/biblia/NAM.json": "05e05a7d95c84d13a6a91b2ba2b212ac",
"assets/assets/biblia/2JN.json": "9d64532092edc112844113bdb4312bef",
"assets/assets/biblia/OBA.json": "829bbd45fd260a58007259ec5b99f095",
"assets/assets/biblia/MAT.json": "b1b9e132caf528d6a306a6de7adbf7f3",
"assets/assets/biblia/DAN.json": "31699bc963f8807b41afbc810e7a6892",
"assets/assets/biblia/PRO.json": "dc380ad39fe56c57df6856b55059eaf3",
"assets/assets/biblia/PHM.json": "9c4a98675fc6cf885583b04cf8746cd0",
"assets/assets/biblia/1KI.json": "06189fdcb15b69a335c4c2c979f3a635",
"assets/assets/biblia/2TI.json": "abade85cd5cea990669e8cd870873e02",
"assets/assets/biblia/JOS.json": "293a12800ccfcc9f924b36a3b503244c",
"assets/assets/biblia/GEN.json": "4b97850da2f010f6bcf91f79cf420f20",
"assets/assets/biblia/ISA.json": "b1b7ffc6a69f3c16ebb93a6ff2c5ac82",
"assets/assets/biblia/ZEC.json": "8cab6d43b222f82f4980942d9343ca65",
"assets/assets/biblia/ECC.json": "87ea9e96c6658599ebdf63615f97c78e",
"assets/assets/logo.png": "1238ec475013a0c0d1b0b571050e903f",
"assets/assets/icone_frente.png": "50786488fa49b1fc218296594252e673",
"assets/assets/logo_ad3.png": "e1ee4089d65d55e34b1c883f5e314fc0",
"assets/assets/icone.png": "a36a1f2f97638f0fd6e765707b957f02",
"assets/assets/harpa.json": "91a747f1e253439dd9f93bb423f1d5b3",
"assets/assets/agenda_2027.json": "820be82a2bab4ed2716761b5e4bd1d4c",
"assets/shaders/ink_sparkle.frag": "ecc85a2e95f5e9f53123dcaf8cb9b6ce",
"assets/AssetManifest.bin.json": "8be6690661be713600e7a70860346bd9",
"flutter_bootstrap.js": "573be7d7ed8a2ca3b17bc5e832bac8ef",
"main.dart.js": "b7808c0d06d76d2acdc5746dd8ac0589",
"icons/Icon-512.png": "33027ee1cc9eea11d26bbf080082a828",
"icons/Icon-192.png": "0081be0cb8d8f1178565d92d1a18239c",
"icons/Icon-maskable-512.png": "33027ee1cc9eea11d26bbf080082a828",
"icons/Icon-maskable-192.png": "0081be0cb8d8f1178565d92d1a18239c"};
// The application shell files that are downloaded before a service worker can
// start.
const CORE = ["main.dart.js",
"index.html",
"flutter_bootstrap.js",
"assets/AssetManifest.bin.json",
"assets/FontManifest.json"];

// During install, the TEMP cache is populated with the application shell files.
self.addEventListener("install", (event) => {
  self.skipWaiting();
  return event.waitUntil(
    caches.open(TEMP).then((cache) => {
      return cache.addAll(
        CORE.map((value) => new Request(value, {'cache': 'reload'})));
    })
  );
});
// During activate, the cache is populated with the temp files downloaded in
// install. If this service worker is upgrading from one with a saved
// MANIFEST, then use this to retain unchanged resource files.
self.addEventListener("activate", function(event) {
  return event.waitUntil(async function() {
    try {
      var contentCache = await caches.open(CACHE_NAME);
      var tempCache = await caches.open(TEMP);
      var manifestCache = await caches.open(MANIFEST);
      var manifest = await manifestCache.match('manifest');
      // When there is no prior manifest, clear the entire cache.
      if (!manifest) {
        await caches.delete(CACHE_NAME);
        contentCache = await caches.open(CACHE_NAME);
        for (var request of await tempCache.keys()) {
          var response = await tempCache.match(request);
          await contentCache.put(request, response);
        }
        await caches.delete(TEMP);
        // Save the manifest to make future upgrades efficient.
        await manifestCache.put('manifest', new Response(JSON.stringify(RESOURCES)));
        // Claim client to enable caching on first launch
        self.clients.claim();
        return;
      }
      var oldManifest = await manifest.json();
      var origin = self.location.origin;
      for (var request of await contentCache.keys()) {
        var key = request.url.substring(origin.length + 1);
        if (key == "") {
          key = "/";
        }
        // If a resource from the old manifest is not in the new cache, or if
        // the MD5 sum has changed, delete it. Otherwise the resource is left
        // in the cache and can be reused by the new service worker.
        if (!RESOURCES[key] || RESOURCES[key] != oldManifest[key]) {
          await contentCache.delete(request);
        }
      }
      // Populate the cache with the app shell TEMP files, potentially overwriting
      // cache files preserved above.
      for (var request of await tempCache.keys()) {
        var response = await tempCache.match(request);
        await contentCache.put(request, response);
      }
      await caches.delete(TEMP);
      // Save the manifest to make future upgrades efficient.
      await manifestCache.put('manifest', new Response(JSON.stringify(RESOURCES)));
      // Claim client to enable caching on first launch
      self.clients.claim();
      return;
    } catch (err) {
      // On an unhandled exception the state of the cache cannot be guaranteed.
      console.error('Failed to upgrade service worker: ' + err);
      await caches.delete(CACHE_NAME);
      await caches.delete(TEMP);
      await caches.delete(MANIFEST);
    }
  }());
});
// The fetch handler redirects requests for RESOURCE files to the service
// worker cache.
self.addEventListener("fetch", (event) => {
  if (event.request.method !== 'GET') {
    return;
  }
  var origin = self.location.origin;
  var key = event.request.url.substring(origin.length + 1);
  // Redirect URLs to the index.html
  if (key.indexOf('?v=') != -1) {
    key = key.split('?v=')[0];
  }
  if (event.request.url == origin || event.request.url.startsWith(origin + '/#') || key == '') {
    key = '/';
  }
  // If the URL is not the RESOURCE list then return to signal that the
  // browser should take over.
  if (!RESOURCES[key]) {
    return;
  }
  // If the URL is the index.html, perform an online-first request.
  if (key == '/') {
    return onlineFirst(event);
  }
  event.respondWith(caches.open(CACHE_NAME)
    .then((cache) =>  {
      return cache.match(event.request).then((response) => {
        // Either respond with the cached resource, or perform a fetch and
        // lazily populate the cache only if the resource was successfully fetched.
        return response || fetch(event.request).then((response) => {
          if (response && Boolean(response.ok)) {
            cache.put(event.request, response.clone());
          }
          return response;
        });
      })
    })
  );
});
self.addEventListener('message', (event) => {
  // SkipWaiting can be used to immediately activate a waiting service worker.
  // This will also require a page refresh triggered by the main worker.
  if (event.data === 'skipWaiting') {
    self.skipWaiting();
    return;
  }
  if (event.data === 'downloadOffline') {
    downloadOffline();
    return;
  }
});
// Download offline will check the RESOURCES for all files not in the cache
// and populate them.
async function downloadOffline() {
  var resources = [];
  var contentCache = await caches.open(CACHE_NAME);
  var currentContent = {};
  for (var request of await contentCache.keys()) {
    var key = request.url.substring(origin.length + 1);
    if (key == "") {
      key = "/";
    }
    currentContent[key] = true;
  }
  for (var resourceKey of Object.keys(RESOURCES)) {
    if (!currentContent[resourceKey]) {
      resources.push(resourceKey);
    }
  }
  return contentCache.addAll(resources);
}
// Attempt to download the resource online before falling back to
// the offline cache.
function onlineFirst(event) {
  return event.respondWith(
    fetch(event.request).then((response) => {
      return caches.open(CACHE_NAME).then((cache) => {
        cache.put(event.request, response.clone());
        return response;
      });
    }).catch((error) => {
      return caches.open(CACHE_NAME).then((cache) => {
        return cache.match(event.request).then((response) => {
          if (response != null) {
            return response;
          }
          throw error;
        });
      });
    })
  );
}
