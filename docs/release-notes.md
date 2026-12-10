# 릴리스 노트

App Store Connect 의 "이번 버전의 새로운 기능" 에 넣는 문구를 버전별로 모아 둔다.
최신 버전이 맨 위. 기준은 직전 `release/*` 브랜치 대비 `main` 의 커밋이다.

```bash
git log --oneline release/1.0.0..main
```

---

## 1.0.1

### 붙여넣기용

```
· 가로로 긴 이미지의 썸네일이 카드 밖으로 넘쳐 제목과 요약을 가리던 문제를 고쳤습니다.
· iCloud 동기화 상태가 항상 '대기 중'에 멈춰 있던 문제를 고쳤습니다. 이제 마지막 동기화 시각이 보입니다.
· 갈피 상세 화면의 상단 버튼을 즐겨찾기와 더보기 메뉴로 정리했습니다.
· 공유 시트로 저장할 때 시트 높이가 내용에 맞게 조절됩니다.
```

### 포함된 변경

| 구분 | 내용 | PR |
|------|------|----|
| Fix | 썸네일이 지정한 프레임 밖으로 넘쳐 본문을 덮는 문제 (`scaledToFill` 이 확대된 크기를 보고해 `clipShape` 가 무력화됨) | [#96](https://github.com/JEONG-J/Galpi/pull/96) |
| Fix | iCloud 동기화 시각이 기록되지 않아 항상 '대기 중' (CloudKit 이벤트 구독 추가) | [#98](https://github.com/JEONG-J/Galpi/pull/98) |
| Design | 갈피 상세 상단 액션을 즐겨찾기 + 더보기 메뉴로 정리 | [#99](https://github.com/JEONG-J/Galpi/pull/99) |
| Design | 저장 시트 세로 리듬 정리 · 콘텐츠 높이에 맞는 시트 | [#100](https://github.com/JEONG-J/Galpi/pull/100) |
| Chore | 앱 기본 언어를 한국어로 고정 (`CFBundleDevelopmentRegion` = ko) | c177969 |
| Chore | 앱 버전 1.0.1 · App Store 제출 자산(스크린샷·개인정보처리방침) | d660b15 · 7fcf6de |
