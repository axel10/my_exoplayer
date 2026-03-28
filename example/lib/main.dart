import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:my_exoplayer/my_exoplayer.dart';
import 'dart:math' as Math;

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blueAccent,
          brightness: Brightness.dark,
        ),
        textTheme: const TextTheme(
          headlineMedium: TextStyle(fontWeight: FontWeight.bold, color: Colors.white),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _isPlaying = false;
  String? _selectedFile;
  String _playerState = 'IDLE';

  bool _isAdvancedEq = true;
  int _advancedBandCount = 10;
  List<double> _advancedBandGains = List.filled(10, 0.0);
  double _advancedPreAmp = 0.0;

  int _systemBandCount = 5;
  List<double> _systemBandGains = List.filled(5, 0.0);
  List<String> _systemFreqLabels = ['60', '230', '910', '3k6', '14k'];
  int _systemMinLevel = -1500;
  int _systemMaxLevel = 1500;

  double _bassBoost = 0.0;

  @override
  void initState() {
    super.initState();
    MyExoplayer.setPlayerStateListener(({
      required String state,
      required bool isPlaying,
      required int durationMs,
      required int positionMs,
    }) {
      if (mounted) {
        setState(() {
          _playerState = state;
          _isPlaying = isPlaying;
        });
      }
    });

    // Initialize EQ state
    _updateEq();
  }

  Future<void> _fetchSystemParams() async {
    final params = await MyExoplayer.getSystemEqualizerParams();
    if (params != null && mounted) {
      setState(() {
        _systemBandCount = params['numBands'] ?? 5;
        _systemBandGains = List.filled(_systemBandCount, 0.0);
        final List<dynamic> freqs = params['frequencies'] ?? [];
        _systemFreqLabels = freqs.map((f) {
          double hz = (f as int) / 1000.0;
          if (hz >= 1000) return '${(hz / 1000).toStringAsFixed(1)}k';
          return hz.toInt().toString();
        }).toList();
        _systemMinLevel = params['minLevel'] ?? -1500;
        _systemMaxLevel = params['maxLevel'] ?? 1500;
      });
    }
  }

  Future<void> _updateEq() async {
    if (_isAdvancedEq) {
      await MyExoplayer.setCppEqualizerEnabled(true);
      await MyExoplayer.setCppEqualizerPreAmp(_advancedPreAmp);
      await MyExoplayer.setCppEqualizerBandCount(_advancedBandCount);
      await MyExoplayer.setCppEqualizerConfig(bandGains: _advancedBandGains);
    } else {
      await MyExoplayer.setCppEqualizerEnabled(false);
      // Ensure system params are fetched if not yet
      if (_systemFreqLabels.length != _systemBandCount) {
        await _fetchSystemParams();
      }
      await MyExoplayer.setEqualizerConfig(
        enabled: true,
        bandGains: _systemBandGains,
        bassBoostDb: _bassBoost,
      );
    }
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.audio);
      if (result != null && result.files.single.path != null) {
        final path = result.files.single.path!;
        setState(() {
          _selectedFile = path;
          _isPlaying = false; // Reset play state when new file is selected
        });
        await MyExoplayer.load(path);
        // Ensure EQ is applied to the new file/session
        await _updateEq();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('File loaded, ready to play!')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error picking file: $e')),
        );
      }
    }
  }

  Future<void> _togglePlay() async {
    if (_selectedFile == null) return;
    try {
      if (_isPlaying) {
        await MyExoplayer.pause();
      } else {
        await MyExoplayer.play();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black87,
      appBar: AppBar(
        title: const Text('VibeFlow Player'),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (context) => _buildEqSheet(),
              );
            },
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.black87, Color(0xFF121212)],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildVisualizerPlaceholder(),
              const SizedBox(height: 24),
              Text(
                _selectedFile != null
                    ? (_selectedFile!.split('/').last.split('\\').last)
                    : 'No music selected',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'State: $_playerState',
                style: const TextStyle(
                  fontSize: 14,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(height: 48),
              ElevatedButton.icon(
                onPressed: _pickFile,
                icon: const Icon(Icons.file_open),
                label: const Text('Select Music'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.blueAccent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    onPressed: _selectedFile == null ? null : _togglePlay,
                    iconSize: 64,
                    icon: Icon(
                      _isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
                      color: _selectedFile == null ? Colors.grey : Colors.blueAccent,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVisualizerPlaceholder() {
    return Container(
      height: 150,
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 32),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Center(
        child: Icon(
          Icons.graphic_eq,
          size: 80,
          color: Colors.blueAccent.withOpacity(0.5),
        ),
      ),
    );
  }

  Widget _buildEqSheet() {
    return StatefulBuilder(
      builder: (context, setSheetState) {
        final currentBands = _isAdvancedEq ? _advancedBandCount : _systemBandCount;
        final currentGains = _isAdvancedEq ? _advancedBandGains : _systemBandGains;

        return Container(
          height: MediaQuery.of(context).size.height * 0.75,
          decoration: const BoxDecoration(
            color: Color(0xFF1E1E1E),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(32),
              topRight: Radius.circular(32),
            ),
          ),
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Equalizer',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                  Row(
                    children: [
                      const Text(
                        'Advanced',
                        style: TextStyle(color: Colors.white70),
                      ),
                      Switch(
                        value: _isAdvancedEq,
                        onChanged: (val) async {
                          setSheetState(() => _isAdvancedEq = val);
                          setState(() => _isAdvancedEq = val);
                          if (!val && _systemFreqLabels.length != _systemBandCount) {
                            await _fetchSystemParams();
                          }
                          await _updateEq();
                          setSheetState(() {}); 
                        },
                        activeColor: Colors.blueAccent,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _isAdvancedEq ? 'High Precision C++ EQ' : 'System EQ',
                    style: const TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.w500),
                  ),
                  if (_isAdvancedEq)
                    DropdownButton<int>(
                      value: _advancedBandCount,
                      dropdownColor: const Color(0xFF2E2E2E),
                      underline: const SizedBox(),
                      style: const TextStyle(color: Colors.blueAccent),
                      items: [5, 10, 15, 20].map((int value) {
                        return DropdownMenuItem<int>(
                          value: value,
                          child: Text('$value Bands', style: const TextStyle(color: Colors.white)),
                        );
                      }).toList(),
                      onChanged: (int? newValue) {
                        if (newValue != null) {
                          setSheetState(() {
                            _advancedBandCount = newValue;
                            _advancedBandGains = List.filled(newValue, 0.0);
                          });
                          setState(() {
                            _advancedBandCount = newValue;
                            _advancedBandGains = List.filled(newValue, 0.0);
                          });
                          _updateEq();
                        }
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: List.generate(currentBands, (index) {
                      String label;
                      if (_isAdvancedEq) {
                        double freq = 31.25 * Math.pow(16000.0 / 31.25, index / (currentBands - 1));
                        if (freq >= 1000) label = '${(freq / 1000).toStringAsFixed(1)}k';
                        else label = freq.toInt().toString();
                      } else {
                        label = (index < _systemFreqLabels.length) ? _systemFreqLabels[index] : '';
                      }
                      return _buildEqSlider(index, label, currentGains, setSheetState);
                    }),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                _isAdvancedEq ? 'Pre-Amp (Master Gain)' : 'Bass Boost',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
              if (_isAdvancedEq)
                Slider(
                  value: _advancedPreAmp,
                  min: -20,
                  max: 20,
                  divisions: 40,
                  label: '${_advancedPreAmp.toInt()} dB',
                  onChanged: (val) {
                    setSheetState(() => _advancedPreAmp = val);
                    setState(() => _advancedPreAmp = val);
                    _updateEq();
                  },
                  activeColor: Colors.purpleAccent,
                )
              else
                Slider(
                  value: _bassBoost,
                  min: 0,
                  max: 15,
                  divisions: 15,
                  label: '${_bassBoost.toInt()} dB',
                  onChanged: (val) {
                    setSheetState(() => _bassBoost = val);
                    setState(() => _bassBoost = val);
                    _updateEq();
                  },
                  activeColor: Colors.blueAccent,
                ),
              Text(
                _isAdvancedEq 
                    ? 'Lower Pre-Amp if you boost bands heavily to avoid audio soft clipping.' 
                    : 'Bass Boost only available in System EQ',
                style: const TextStyle(fontSize: 10, color: Colors.white38, fontStyle: FontStyle.italic),
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEqSlider(int index, String label, List<double> gains, StateSetter setSheetState) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          Expanded(
            child: RotatedBox(
              quarterTurns: 3,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                ),
                child: Slider(
                  value: gains[index],
                  min: -15,
                  max: 15,
                  divisions: 30,
                  onChanged: (val) {
                    setSheetState(() => gains[index] = val);
                    setState(() {});
                    _updateEq();
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: const TextStyle(color: Colors.white60, fontSize: 10),
          ),
          Text(
            '${gains[index].toInt()}',
            style: const TextStyle(color: Colors.blueAccent, fontSize: 10, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
