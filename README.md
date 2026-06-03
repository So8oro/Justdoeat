# Just Do Eat (JDE)

<p align="center">
  <a href="https://www.notion.so/10-10-11-28-27e0d8a21a9780499db3d73157e7a5ec">📒 팀 노션</a> &nbsp;|&nbsp;
  <a href="https://lab.ssafy.com/s13-final/S13P31A701">📦 GitLab</a> &nbsp;|&nbsp;
  <a href="exec/README.md">🚀 배포·포팅 매뉴얼</a>
</p>

> ⚠️ 현재 **운영 서비스 배포가 중지**된 상태입니다. `justdoeat.ai.kr` 바로가기·Swagger는 동작하지 않을 수 있으며, 로컬 실행은 `exec/README.md`를 참고해 주세요.

<br/>

## 🗂️ 팀 문서 & 자료 링크

<p align="center">
  <a href="https://www.notion.so/10-10-11-28-27e0d8a21a9780499db3d73157e7a5ec">📒 팀 노션</a> &nbsp;|&nbsp;
  <a href="https://lab.ssafy.com/s13-final/S13P31A701">📦 GitLab 저장소</a>
</p>

<br/>
<br/>

## 🧑‍💻 역할 및 기여

| 담당자 | 주요 작업 |
|-------------|-----------|
| **김현우** | **Backend · Data** — 사용자·식당·태그·활동 로그 중심 **RDB·ERD 설계** (추천 로직 변경 시에도 기존 데이터 재사용 가능하도록 도메인 분리)<br>- **온보딩**(먹BTI·빙고) 도메인 로직 및 REST API 설계·구현<br>- 컨트롤러·서비스·리포지토리 **단위 테스트(TDD)** 작성 |
| **장은지** | **Backend · AI** — **ML + 규칙 하이브리드 추천** 로직 설계 (`cbf_v1.2` / `ml_v1`)<br>- **FastAPI** 점수 엔진 구현 (`/score/personal`, `/score/group`)<br>- 합성 학습 데이터·LightGBM 파이프라인 및 Spring 연동 |
| **김희진** | **Backend** — **로그인·로그아웃** 및 JWT 인증 플로우<br>- 모임·약속·식당·메인 피드 등 **핵심 REST API** 구현 |
| **신승민** | **Infra** — Docker·Docker Compose·Nginx·Jenkins 기반 **배포·CI/CD**<br>- SSL·서버 환경 구성 및 운영 스크립트 |
| **이지우** | **Frontend · Design** — **UI/UX 설계**, Figma 프로토타입·디자인 시스템<br>- 화면 구조 정의 및 프론트 구현 가이드 |
| **한영균** | **Frontend** — React 페이지 **UI 구현·API 연동** (메인·피드·모임·약속·식당 상세 등, 팀 내 분담) |
| **전유진** | **Frontend** — **MSW** 기반 API 목업으로 백엔드와 **병렬 개발** 환경 구축<br>- 프론트 페이지 구현·API 연동 (팀 내 분담) |

<br/>
<br/>

## 👋 프로젝트 소개

### 🍽️ *"고민은 그만, 먹으러 가자!"*

**Just Do Eat (JDE)**는 **나만의 음식 취향을 발견**하고, **위치·취향 기반 맞춤 맛집**을 추천받으며, **모임원과 함께 식당을 정하는** 모바일 웹 서비스입니다.

- **먹BTI + 빙고 온보딩**으로 16가지 음식 성향과 태그 기반 취향 프로필을 만듭니다.
- **스와이프 피드**에서 HOLD / DISLIKE / SELECT로 취향을 학습하고, **ML·규칙 하이브리드 추천**을 받습니다.
- **모임(룸) · 약속(플랜)**을 만들고, **투표·룰렛**으로 최종 식당을 결정합니다.
- **강남권 식당 데이터**는 Kakao Local API·크롤링 파이프라인으로 수집·정제해 PostGIS에 저장합니다.

**서비스 URL (배포 중지):** https://justdoeat.ai.kr

<br/>
<br/>

## 🧩 고민과 해결 방안

### 🤖 규칙 기반 추천과 ML의 공존

개인·그룹 피드는 수백 개의 후보 식당에 대해 실시간 점수가 필요했습니다. 처음부터 ML만 쓰면 **해석 가능성·콜드스타트·운영 리스크**가 있고, 규칙만 쓰면 **미세한 취향 차이**를 놓칠 수 있었습니다.

**FastAPI 점수 엔진**에 태그 CBF + 개인 선호 + 거리 감쇠 규칙(`cbf_v1.2`)을 구현하고, 동일 로직으로 라벨을 만든 **합성 데이터 → LightGBM(`ml_v1`)** 을 학습했습니다. 최종 점수는 `base_score × (1 − λ) + ml_prob × λ`로 결합하며, 장애 시 **`algo=cbf_v1.2`로 즉시 폴백**할 수 있게 설계했습니다.

- 규칙 엔진: `fastapi-score/app/services/scoring.py`
- ML 결합: `fastapi-score/app/services/ml_scoring.py`
- 학습 파이프라인: `pipelines/python/synthetic_data/`
- Spring 연동(피드 기본 `ml_v1`): `back/main-server/.../MainQueryServiceImpl.java`

<br/>

### 📍 위치 기반 검색과 약속 후보 선정

“내 주변”, “약속 장소 근처” 식당을 빠르게 찾으려면 위도·경도 단순 비교만으로는 부족했습니다.

**PostgreSQL + PostGIS**로 `geometry(Point, 4326)`를 저장하고, `ST_DWithin` / `ST_Distance`로 반경 검색·거리 정렬을 수행합니다. 점수 엔진에는 **700m 이하 거리 감쇠 없음, 이후 지수 감쇠**를 적용해 “가까울수록 우선”을 반영했습니다.

- 스키마: `back/db_script/00_schema.sql`
- 쿼리: `back/main-server/.../RestaurantRepository.java`

<br/>

### 👥 그룹 식당 결정 — 한 명의 불만도 반영하기

모임 추천은 “평균이 높은 곳”보다 **누군가 강하게 싫어하는 곳을 피하는 것**이 중요했습니다.

그룹 점수에 **Softmin**을 적용해 낮은 개인 점수에 민감하게 반응하도록 했고, 약속 단위로는 **투표(1인 1표·재투표)·룰렛** 도구를 제공합니다. OPEN 상태의 후보 목록은 **Redis**에 캐시해 반복 조회 비용을 줄였습니다.

- 그룹 점수: `fastapi-score/app/services/scoring.py` (`_softmin`)
- 결정 도구: `PlanDecisionTool` (VOTE, ROULETTE, DIRECT, TOURNEY)
- API: `back/main-server/.../PlanDecisionController.java`

<br/>

### 🏗️ Spring Boot + FastAPI 이중 서버 구조

추천·ML 실험은 Python이 유리하고, 회원·모임·트랜잭션은 Spring이 유리했습니다.

**Spring Boot(main-server)** 는 비즈니스 API·JWT·DB 트랜잭션을 담당하고, **FastAPI(ai)** 는 `/score/personal`, `/score/group`만 전담합니다. **Nginx**가 `/` → SPA, `/api/` → Spring, `/ai/` → FastAPI로 라우팅해 단일 도메인으로 서비스합니다.

- Nginx: `back/nginx/conf.d/default.conf`
- 로컬 실행: `back/docker-compose.local.yml`
- 운영 가이드: `exec/README.md`

<br/>

### 📦 식당 데이터 수집 파이프라인

초기 서비스에 필요한 강남권 식당·메뉴·태그 데이터를 안정적으로 확보해야 했습니다.

1. **Kakao Local API** — hex grid(35m) 기준 FD6(음식점) 수집·메타 보강 (`pipelines/python/map_api/`)
2. **Diningcode 크롤링** — Selenium 기반 보조 수집 (`pipelines/python/web_scrapers/`)
3. **DB 적재** — `staging_restaurant_raw` → `restaurant` / `restaurant_tag` merge (`back/db_script/`)

<br/>
<br/>

## 🎯 주요 기능 소개

### 🧪 먹BTI · 빙고 온보딩
> **"나만의 음식 DNA를 찾아보세요"**

**먹BTI** 설문과 **호불호 빙고**로 취향을 수집하고, 16가지 유형 결과를 공유·**회원가입 시 태그 선호도**로 반영합니다.

<table align="center">
  <tr>
    <td align="center" width="280">
      <img src="assets/온보딩 퀴즈.png" width="240" alt="먹BTI 설문" /><br/>
      <sub>먹BTI 설문</sub>
    </td>
    <td align="center" width="280">
      <img src="assets/온보딩 호불호빙고.png" width="240" alt="호불호 빙고" /><br/>
      <sub>호불호 빙고</sub>
    </td>
  </tr>
  <tr>
    <td align="center" colspan="2">
      <img src="assets/먹BTI 결과.png" width="240" alt="먹BTI 결과" /><br/>
      <sub>먹BTI 결과 · 회원가입 연동</sub>
    </td>
  </tr>
</table>

<br/>

### 📱 맞춤 스와이프 피드
> **"스와이프 한 번으로 취향 학습"**

**HOLD / DISLIKE / SELECT** 액션으로 피드를 탐색하고, ML·규칙 기반 개인화 점수로 다음 후보를 추천합니다.

<p align="center">
  <img src="assets/스와이프 - 갈게요.png" width="280" alt="스와이프 피드" /><br/>
  <sub>스와이프 피드 (SELECT)</sub>
</p>

<br/>

### 🏠 메인 · 인기 맛집 · 방문 피드백
> **"지금 이 동네, 뭐가 핫할까?"**

**상권(지역) 선택**, 카테고리별 **인기 식당 Top10**, 이전에 선택한 식당에 대한 **방문 여부 피드백**으로 추천을 보완합니다.

<table align="center">
  <tr>
    <td align="center" width="280">
      <img src="assets/메인 화면.png" width="240" alt="메인 페이지" /><br/>
      <sub>메인 · 인기 식당</sub>
    </td>
    <td align="center" width="280">
      <img src="assets/메인화면2 - 약속 종료 후 방문시.png" width="240" alt="방문 피드백" /><br/>
      <sub>방문 여부 피드백</sub>
    </td>
  </tr>
</table>

<br/>

### 👥 모임 · 약속
> **"친구들과 함께 약속 잡기"**

**모임(룸) 생성·초대 링크 공유**, 멤버 관리, **약속(플랜) 생성**과 **후보 식당 세트** 추천까지 한 흐름으로 이어집니다.

<table align="center">
  <tr>
    <td align="center" width="50%">
      <img src="assets/모임 목록.png" width="240" alt="모임 목록" /><br/>
      <sub>모임 목록</sub>
    </td>
    <td align="center" width="50%">
      <img src="assets/모임 상세페이지.png" width="240" alt="모임 상세" /><br/>
      <sub>모임 상세 · 약속</sub>
    </td>
  </tr>
  <tr>
    <td align="center" colspan="2">
      <img src="assets/모임링크 공유.png" width="240" alt="모임 초대 링크 공유" /><br/>
      <sub>모임 초대 링크 공유</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="assets/약속장소세트-추천-상단.png" width="240" alt="약속 후보 식당 목록" /><br/>
      <sub>후보 식당 목록</sub>
    </td>
    <td align="center" width="50%">
      <img src="assets/약속장소세트-추천-하단.png" width="240" alt="세트 이동 및 결정" /><br/>
      <sub>세트 이동 · 결정 도구</sub>
    </td>
  </tr>
</table>

<br/>

### 🗳️ 투표 · 🎰 룰렛
> **"의견이 갈릴 땐, 공정하게 한 곳으로"**

후보 식당 중 **투표**로 합의하거나 **룰렛**으로 무작위 확정합니다.

<table align="center">
  <tr>
    <td align="center" width="280">
      <img src="assets/약속장소 투표.png" width="240" alt="약속 장소 투표" /><br/>
      <sub>약속 장소 투표</sub>
    </td>
    <td align="center" width="280">
      <img src="assets/모임 장소 룰렛.png" width="240" alt="모임 장소 룰렛" /><br/>
      <sub>모임 장소 룰렛</sub>
    </td>
  </tr>
</table>

<br/>

### 🔍 식당 상세 · 검색 · 즐겨찾기
> **"메뉴, 위치, 리뷰를 한눈에"**

메뉴·평점·설명을 확인하고, **카카오맵**으로 위치를 이어서 봅니다. **검색·북마크**로 관심 식당을 저장합니다.

<p align="center">
  <img src="assets/식당 상세 정보 확인.png" width="280" alt="식당 상세" /><br/>
  <sub>식당 상세 · 메뉴 · 카카오맵</sub>
</p>

<br/>

### 🔐 회원가입 · 로그인
> **"온보딩 결과로 바로 가입"**

먹BTI 결과 화면의 **이 결과로 회원가입하기**로 온보딩 취향을 계정에 반영합니다. 아이디·비밀번호 **로그인/로그아웃(JWT)** 과 **S3 프로필 이미지** 업로드를 지원하며, 비로그인 사용자는 모임·즐겨찾기·마이페이지 접근이 제한됩니다.

<br/>

## ✅ 서비스 구조도

```mermaid
flowchart TB
  subgraph Client
    FE[React + Vite SPA]
  end

  subgraph Edge
    NG[Nginx<br/>justdoeat.ai.kr]
  end

  subgraph App
    BE[Spring Boot<br/>main-server :8080]
    AI[FastAPI<br/>ai-server :8000]
  end

  subgraph Data
    PG[(PostgreSQL + PostGIS)]
    RD[(Redis)]
    S3[(AWS S3)]
  end

  subgraph Observability
    PR[Prometheus]
    GF[Grafana]
  end

  FE --> NG
  NG -->|"/"| FE
  NG -->|"/api/"| BE
  NG -->|"/ai/"| AI
  BE --> PG
  BE --> RD
  BE --> S3
  BE -->|score HTTP| AI
  AI --> PG
  BE --> PR
  PR --> GF
```

| 경로 | 설명 |
|------|------|
| `/` | React SPA (정적 파일) |
| `/api/` | Spring Boot REST API |
| `/ai/` | FastAPI 추천·점수 API (`/docs`) |

<br/>
<br/>

## ⚒️ Tech Stacks

| 분류 | 기술 스택 |
|------|-----------|
| **Frontend** | [![My Skills](https://skillicons.dev/icons?i=react,vite,tailwind,ts,nodejs)](https://skillicons.dev) React Query, Zustand, Axios, MSW, Kakao Maps API |
| **Backend** | [![My Skills](https://skillicons.dev/icons?i=java,spring,hibernate,gradle)](https://skillicons.dev) Spring Security, JWT, Flyway, WebFlux |
| **AI / Data** | Python, FastAPI, LightGBM, scikit-learn, pandas, Selenium, BeautifulSoup |
| **Database / Infra** | [![My Skills](https://skillicons.dev/icons?i=postgres,nginx,aws,redis)](https://skillicons.dev) PostGIS, AWS S3 |
| **배포** | [![My Skills](https://skillicons.dev/icons?i=docker,jenkins)](https://skillicons.dev) Docker Compose, Jenkins, Let's Encrypt |
| **협업 / 개발도구** | [![My Skills](https://skillicons.dev/icons?i=git,gitlab)](https://skillicons.dev) Git, GitLab |

<br/>
<br/>

## 📁 프로젝트 구조

```
S13P31A701/
├── frontend/JDE/          # React + Vite 프론트엔드
├── back/main-server/      # Spring Boot API
├── back/nginx/            # Nginx 설정
├── back/db_script/        # DB 스키마·머지·시드
├── fastapi-score/         # 추천·점수 AI 서버
├── pipelines/python/      # 데이터 수집·ML 학습 파이프라인
└── exec/                  # 배포·포팅 매뉴얼
```

<br/>
<br/>

## 🤼 팀원 소개

| 김현우 | 장은지 | 김희진 | 신승민 |
|:---:|:---:|:---:|:---:|
| **Backend · Data** | **Backend · AI** | **Backend** | **Infra** |

| 이지우 | 한영균 | 전유진 |
|:---:|:---:|:---:|
| **Frontend · Design** | **Frontend** | **Frontend** |
