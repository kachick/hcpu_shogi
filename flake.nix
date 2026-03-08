{
  description = "hcpu_shogi - USI shogi engine with ONNX Runtime support";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        model = pkgs.fetchzip {
          url = "https://github.com/toame/hcpu_shogi/releases/download/20230224/model-20230224.zip";
          hash = "sha256-Lptn2gQibEOf/qY5LO3V07o2RbImbsfCmtJUyh3kAEU=";
        };
      in
      {
        packages.default = pkgs.stdenv.mkDerivation (finalAttrs: {
          pname = "hcpu_shogi";
          version = "0.1.0";

          src = ./.;

          nativeBuildInputs = [ pkgs.gcc ];
          buildInputs = [ pkgs.onnxruntime ];

          buildPhase = ''
            mkdir -p bin obj
            
            # Common flags
            CXXFLAGS="-std=c++17 -Ofast -fopenmp -DNDEBUG -DPV_MATE_SEARCH -DWIN_TYPE_DOUBLE -DMATE_SEARCH_DEPTH=5 -DTHREAD_POOL -DHAVE_SSE4 -DHAVE_SSE42 -DHAVE_BMI2 -DHAVE_AVX2 -msse4.2 -mbmi2 -mavx2 -DONNXRUNTIME"
            INCLUDES="-Iusi -Icppshogi -Iusi_onnxruntime -I${pkgs.onnxruntime}/include/onnxruntime"
            LDFLAGS="-lpthread -lonnxruntime -flto"

            # Sources
            CPPSHOGI_SOURCES="bitboard.cpp book.cpp common.cpp cppshogi.cpp generateMoves.cpp hand.cpp init.cpp move.cpp mt64bit.cpp position.cpp search.cpp square.cpp usi.cpp dtype.cpp"
            USI_SOURCES="main.cpp dfpn.cpp Message.cpp UctSearch.cpp Node.cpp PvMateSearch.cpp"

            echo "Compiling cppshogi..."
            for f in $CPPSHOGI_SOURCES; do
              g++ $CXXFLAGS $INCLUDES -c cppshogi/$f -o obj/''${f%.cpp}.o
            done

            echo "Compiling usi..."
            cd usi
            for f in $USI_SOURCES; do
              g++ $CXXFLAGS $INCLUDES -I../cppshogi -I../usi_onnxruntime -c $f -o ../obj/''${f%.cpp}.o
            done

            echo "Compiling nn_onnxruntime..."
            g++ $CXXFLAGS $INCLUDES -I../cppshogi -c ../usi_onnxruntime/nn_onnxruntime.cpp -o ../obj/nn_onnxruntime.o
            
            cd ..
            echo "Linking..."
            g++ -o bin/usi obj/*.o $LDFLAGS $CXXFLAGS
          '';

          installPhase = ''
            mkdir -p $out/bin
            cp bin/usi $out/bin/hcpu_shogi
          '';

          passthru.tests = {
            usi = pkgs.runCommand "${finalAttrs.pname}-test-usi" {
              nativeBuildInputs = [ finalAttrs.finalPackage ];
            } ''
              # Test USI command
              echo "usi" | hcpu_shogi | grep -q "usiok"
              
              # Test isready with model
              (
                echo "setoption name DNN_Model value ${model}/model_20230224.onnx"
                echo "isready"
              ) | hcpu_shogi | tee $out | grep -q "readyok"
            '';
          };
        });

        devShells.default = pkgs.mkShell {
          buildInputs = [ pkgs.onnxruntime pkgs.gcc ];
        };
      }
    );
}
