# Kana Practice (SwiftUI / iOS 16+)

## GitHub에서 IPA 만들기 (Windows 가능)

1. 새 GitHub 저장소를 생성합니다. ZIP을 풀고 **KanaPractice 폴더 내부**를 저장소 루트에 올립니다. `.github/workflows/build-ipa.yml`도 반드시 포함합니다.
2. 기본 브랜치 `main`에 push하면 빌드가 자동으로 시작됩니다. 또는 Actions > Build Kana Practice IPA > Run workflow를 실행합니다.
3. 완료된 실행 하단 Artifacts > KanaPractice-IPA를 내려받고 압축을 풀면 IPA가 들어 있습니다.
4. 기본 빌드는 **미서명 IPA**입니다. 일반 아이폰에서 직접 설치할 수 없으며, 적합한 서명/프로비저닝 또는 별도의 지원되는 설치 절차가 필요합니다.

Windows PowerShell에서 git을 사용한다면 ZIP을 푼 뒤 KanaPractice 폴더로 이동하여:

```powershell
git init
git add .
git commit -m "Initial Kana Practice"
git branch -M main
git remote add origin https://github.com/YOUR_ACCOUNT/YOUR_REPO.git
git push -u origin main
```

### 서명된 IPA (선택)

등록된 기기용 Development 또는 Ad Hoc 프로비저닝 프로파일과 해당 개인키가 포함된 P12 인증서가 필요합니다. GitHub 저장소 Settings > Secrets and variables > Actions에 다음 Repository secrets를 추가합니다.

- `BUILD_CERTIFICATE_BASE64`: P12 파일 Base64 문자열
- `P12_PASSWORD`: P12 비밀번호 (비밀번호가 없으면 빈 값)
- `BUILD_PROVISION_PROFILE_BASE64`: mobileprovision 파일 Base64 문자열
- `APPLE_TEAM_ID`: Apple 개발자 Team ID

Repository variables:
- `BUNDLE_ID`: 프로파일과 일치하는 앱 ID (기본 com.kanapractice.trainer)
- `CODE_SIGN_IDENTITY`: Development 인증서면 `Apple Development` (기본), Ad Hoc 배포 인증서면 `Apple Distribution`

PowerShell에서 파일을 Base64로 복사하는 예:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path .\certificate.p12))) | Set-Clipboard
[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path .\profile.mobileprovision))) | Set-Clipboard
```

Run workflow에서 signed 옵션을 체크하고 실행합니다. 이 방식은 등록된 기기 설치용이며 App Store/TestFlight 제출용 export 작업은 포함하지 않습니다. 인증서, 개인키, 프로파일은 Git 저장소에 직접 올리지 마십시오. 서명 및 기기 설치는 실제 인증서로 검증해야 합니다.

## Mac에서 프로젝트 열기

```sh
brew install xcodegen
xcodegen generate
open KanaPractice.xcodeproj
```

XcodeGen이 project.yml로 Xcode 프로젝트를 생성합니다. GitHub Actions에서도 자동 실행합니다. 외부 Swift 패키지는 없습니다. iOS 16 이상을 대상으로 합니다.

## 앱 사용법

- iOS 설정 > 일반 > 키보드 > 키보드 > 새로운 키보드 추가에서 일본어(가나 또는 로마자)를 추가합니다. 앱에서 지구본 키를 눌러 일본어 키보드로 전환합니다.
- 키보드 아이콘: 키보드 열기/닫기. 설정 아이콘: 출제 범위 선택. 최소 한 그룹 유지. 완료 시 저장, 취소 시 원래 설정 유지.
- 히라가나 및 가타카나 각각 청음 46자, 탁음 20자, 반탁음 5자, 작은 글자 9자. 전체 160자. ゔ/ヴ, 역사적 가나, 장음 부호 및 두 글자 요음은 제외합니다.
- 마지막 글자만 화면에 표시하고 원본 입력을 지우지 않습니다. 정답이면 초록색, 1초 뒤 다음 문제. 오답은 빨간색, 1초 후 기본색 복귀. 그 전에도 바로 재입력 가능.
- 입력 조합 중인 문자도 NFC 정규화하여 판정합니다. 탁음/반탁음으로 변환할 수 있는 같은 계열의 중간 문자 및 해당 가타카나로 변환 중인 히라가나, 로마자 조합은 오답 횟수에 넣지 않습니다. 같은 입력 이벤트는 중복 계산하지 않습니다. 삭제로 드러난 이전 글자를 정답으로 인정하지 않습니다.
- 평균 정답 시간 = 각 문제 출제부터 정답까지의 경과 시간 평균(오답 후 재입력 시간 포함, 설정창 시간 제외). 평균 정답률 = 정답 / (정답 + 오답) × 100. 앱 프로세스 재시작 시 통계 초기화. 설정은 저장됩니다. 정답 피드백 중의 입력은 표시만 되고 채점하지 않습니다.
- 프로젝트의 학습 로직 테스트는 Linux Swift에서 실행했습니다. SwiftUI/UIKit 실제 빌드, IME 동작 및 서명은 macOS/iPhone에서 검증해야 합니다.

## 파일

- `KanaPractice/KanaPracticeApp.swift`: 화면, 설정, 상태 관리
- `KanaPractice/KanaTextField.swift`: UIKit 키보드 및 IME 연동
- `KanaPractice/PracticeSession.swift`: 문자 그룹, 출제, 입력 판정, 통계
- `Tests/main.swift`: 학습 엔진 테스트
- `project.yml`: XcodeGen 설정
- `.github/workflows/build-ipa.yml`: GitHub Actions 빌드
