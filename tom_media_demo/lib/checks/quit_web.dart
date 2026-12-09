/// A page cannot end its process; an unattended run is desktop only.
Future<Never> quit(int code) =>
    throw UnsupportedError('an unattended run needs a desktop platform');
