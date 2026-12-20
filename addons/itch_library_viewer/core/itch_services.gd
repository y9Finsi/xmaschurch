@tool
extends Node
## Container for every non-UI service. Instanced once by the plugin and added
## as its child, so the HTTPRequest nodes inside the queues are in the tree.
##
## The UI receives this object and pulls what it needs from it, which keeps the
## panels free of construction logic and gives _exit_tree() a single thing to
## shut down.

const ItchSettings = preload("res://addons/itch_library_viewer/core/itch_settings.gd")
const ItchHttpQueue = preload("res://addons/itch_library_viewer/core/itch_http_queue.gd")
const ItchApiClient = preload("res://addons/itch_library_viewer/core/itch_api_client.gd")
const ItchLibraryStore = preload("res://addons/itch_library_viewer/core/itch_library_store.gd")
const ItchCoverCache = preload("res://addons/itch_library_viewer/core/itch_cover_cache.gd")
const ItchDownloadManager = preload("res://addons/itch_library_viewer/core/itch_download_manager.gd")
const ItchZipExtractor = preload("res://addons/itch_library_viewer/core/itch_zip_extractor.gd")

var settings: ItchSettings = null
var api_queue: ItchHttpQueue = null
var image_queue: ItchHttpQueue = null
var download_queue: ItchHttpQueue = null
var api_client: ItchApiClient = null
var library: ItchLibraryStore = null
var covers: ItchCoverCache = null
var downloads: ItchDownloadManager = null
var extractor: ItchZipExtractor = null


## Resolved in _enter_tree rather than _ready because the plugin adds this
## scene during its own _enter_tree, and a node added while its parent is still
## entering the tree does not get _ready() until later — leaving @onready refs
## null at the moment the plugin hands them to the UI.
func _enter_tree() -> void:
	settings = $Settings as ItchSettings
	api_queue = $ApiQueue as ItchHttpQueue
	image_queue = $ImageQueue as ItchHttpQueue
	download_queue = $DownloadQueue as ItchHttpQueue
	api_client = $ApiClient as ItchApiClient
	library = $LibraryStore as ItchLibraryStore
	covers = $CoverCache as ItchCoverCache
	downloads = $DownloadManager as ItchDownloadManager
	extractor = $ZipExtractor as ItchZipExtractor

	api_client.configure(api_queue, settings)
	library.configure(api_client, settings)
	covers.configure(image_queue, settings)
	downloads.configure(download_queue, api_client, settings)


## Cancels every in-flight and queued request. Called by the plugin before it
## frees anything, so no coroutine resumes against a freed node.
func shutdown() -> void:
	for queue: ItchHttpQueue in [api_queue, image_queue, download_queue]:
		if is_instance_valid(queue):
			queue.shutdown()
