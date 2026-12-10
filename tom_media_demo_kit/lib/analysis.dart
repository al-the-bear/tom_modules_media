/// The analysis screen and check over the `tom_media_analysis` and
/// `tom_media_extract` interfaces: the host opens the analyzers with models
/// ([AnalysisModelsOpener]) and passes its extractor; the signal is measured
/// by `tom_media_analysis_dart`.
library;

export 'src/analysis/check.dart'
    show AnalysisBounds, AnalysisCheck, runAnalysisCheck;
export 'src/analysis/check_page.dart' show AnalysisCheckPage;
export 'src/analysis/fixtures.dart' show AnalysisFixtures;
export 'src/analysis/models.dart' show AnalysisModels, AnalysisModelsOpener;
export 'src/analysis/music.dart'
    show
        MusicAnalyzerFactory,
        MusicFiguresView,
        musicFigures,
        musicKeyName,
        musicKeyText,
        musicMisses,
        musicTempoBound,
        musicTempoText;
export 'src/analysis/view.dart' show AnalysisView;
