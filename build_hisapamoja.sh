#!/bin/bash
set -e

echo "Creating HisaPamoja Full-Stack Project..."
mkdir -p hisapamoja-nse/database
mkdir -p hisapamoja-nse/backend/src/{config,middleware,services,routes}
mkdir -p hisapamoja-nse/frontend/src/{context,data,components}

# ==========================================
# 1. DATABASE SCHEMA & SEED
# ==========================================
cat << 'EOF' > hisapamoja-nse/database/init.sql
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

CREATE TABLE IF NOT EXISTS users (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    full_name VARCHAR(120) NOT NULL,
    phone_number VARCHAR(15) UNIQUE NOT NULL,
    national_id VARCHAR(30),
    kra_pin VARCHAR(20),
    cdsc_number VARCHAR(30),
    preferred_lang VARCHAR(5) DEFAULT 'en' CHECK (preferred_lang IN ('en', 'sw', 'fr')),
    kyc_verified BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS otp_codes (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    phone_number VARCHAR(15) NOT NULL,
    otp_hash VARCHAR(255) NOT NULL,
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    verified BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS wallets (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID UNIQUE REFERENCES users(id) ON DELETE CASCADE,
    balance_kes NUMERIC(14, 2) DEFAULT 0.00 CHECK (balance_kes >= 0),
    virtual_balance_kes NUMERIC(14, 2) DEFAULT 50000.00 CHECK (virtual_balance_kes >= 0),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS chamas (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name VARCHAR(120) NOT NULL,
    registration_no VARCHAR(50),
    group_kra_pin VARCHAR(20),
    group_cdsc_number VARCHAR(30),
    quorum_percent INT DEFAULT 60 CHECK (quorum_percent BETWEEN 1 AND 100),
    officials_required INT DEFAULT 2,
    monthly_target_kes NUMERIC(14, 2) DEFAULT 5000.00,
    wallet_balance_kes NUMERIC(14, 2) DEFAULT 0.00 CHECK (wallet_balance_kes >= 0),
    virtual_balance_kes NUMERIC(14, 2) DEFAULT 250000.00,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS chama_members (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    chama_id UUID REFERENCES chamas(id) ON DELETE CASCADE,
    user_id UUID REFERENCES users(id) ON DELETE CASCADE,
    role VARCHAR(20) DEFAULT 'MEMBER' CHECK (role IN ('CHAIR', 'TREASURER', 'SECRETARY', 'MEMBER')),
    contribution_status VARCHAR(20) DEFAULT 'PENDING' CHECK (contribution_status IN ('PAID', 'PENDING')),
    total_contributed_kes NUMERIC(14, 2) DEFAULT 0.00,
    UNIQUE(chama_id, user_id)
);

CREATE TABLE IF NOT EXISTS mpesa_transactions (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    checkout_request_id VARCHAR(100) UNIQUE NOT NULL,
    merchant_request_id VARCHAR(100),
    mpesa_receipt_number VARCHAR(50) UNIQUE,
    account_type VARCHAR(15) NOT NULL CHECK (account_type IN ('INDIVIDUAL', 'CHAMA')),
    user_id UUID REFERENCES users(id),
    chama_id UUID REFERENCES chamas(id),
    phone_number VARCHAR(15) NOT NULL,
    amount_kes NUMERIC(14, 2) NOT NULL CHECK (amount_kes > 0),
    status VARCHAR(20) DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'COMPLETED', 'FAILED')),
    result_desc TEXT,
    raw_callback_json JSONB,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS chama_proposals (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    chama_id UUID REFERENCES chamas(id) ON DELETE CASCADE,
    proposed_by UUID REFERENCES users(id),
    ticker VARCHAR(10) NOT NULL,
    company_name VARCHAR(120) NOT NULL,
    action VARCHAR(10) NOT NULL CHECK (action IN ('BUY', 'SELL')),
    quantity INT NOT NULL CHECK (quantity > 0),
    target_price_kes NUMERIC(12, 2) NOT NULL,
    fees_kes NUMERIC(12, 2) NOT NULL,
    total_cost_kes NUMERIC(14, 2) NOT NULL,
    is_sandbox BOOLEAN DEFAULT FALSE,
    status VARCHAR(20) DEFAULT 'OPEN' CHECK (status IN ('OPEN', 'APPROVED', 'REJECTED', 'EXECUTED')),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS chama_votes (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    proposal_id UUID REFERENCES chama_proposals(id) ON DELETE CASCADE,
    user_id UUID REFERENCES users(id) ON DELETE CASCADE,
    vote VARCHAR(10) NOT NULL CHECK (vote IN ('APPROVE', 'REJECT')),
    voted_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    UNIQUE(proposal_id, user_id)
);

CREATE TABLE IF NOT EXISTS portfolio_holdings (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    owner_type VARCHAR(15) NOT NULL CHECK (owner_type IN ('INDIVIDUAL', 'CHAMA')),
    owner_id UUID NOT NULL,
    ticker VARCHAR(10) NOT NULL,
    company_name VARCHAR(120) NOT NULL,
    shares INT NOT NULL DEFAULT 0,
    avg_buy_price_kes NUMERIC(12, 2) NOT NULL,
    is_sandbox BOOLEAN DEFAULT FALSE,
    UNIQUE(owner_type, owner_id, ticker, is_sandbox)
);

CREATE TABLE IF NOT EXISTS broker_orders (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    owner_type VARCHAR(15) NOT NULL CHECK (owner_type IN ('INDIVIDUAL', 'CHAMA')),
    owner_id UUID NOT NULL,
    chama_proposal_id UUID REFERENCES chama_proposals(id),
    cdsc_number VARCHAR(30) NOT NULL,
    broker_code VARCHAR(30) NOT NULL DEFAULT 'GEN_IB',
    broker_order_ref VARCHAR(100) UNIQUE,
    ticker VARCHAR(10) NOT NULL,
    side VARCHAR(10) NOT NULL CHECK (side IN ('BUY', 'SELL')),
    quantity INT NOT NULL CHECK (quantity > 0),
    limit_price_kes NUMERIC(12, 2) NOT NULL,
    fees_kes NUMERIC(12, 2) NOT NULL,
    total_kes NUMERIC(14, 2) NOT NULL,
    is_sandbox BOOLEAN DEFAULT FALSE,
    status VARCHAR(25) DEFAULT 'QUEUED',
    broker_response_json JSONB,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Demo Seed Data
INSERT INTO users (id, full_name, phone_number, national_id, kra_pin, cdsc_number, preferred_lang, kyc_verified)
VALUES ('11111111-1111-1111-1111-111111111111', 'Wanjiku Kamau', '254712345678', '32984512', 'A009876543Z', 'CDSC-0019283', 'en', TRUE)
ON CONFLICT DO NOTHING;

INSERT INTO wallets (user_id, balance_kes, virtual_balance_kes)
VALUES ('11111111-1111-1111-1111-111111111111', 12500.00, 50000.00)
ON CONFLICT DO NOTHING;

INSERT INTO chamas (id, name, registration_no, group_kra_pin, group_cdsc_number, quorum_percent, monthly_target_kes, wallet_balance_kes, virtual_balance_kes)
VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Umoja Wealth Builders Chama', 'CHM/NRB/2024/8841', 'P051992831L', 'CDSC-GRP-9921', 60, 5000.00, 48000.00, 250000.00)
ON CONFLICT DO NOTHING;

INSERT INTO chama_members (chama_id, user_id, role, contribution_status, total_contributed_kes)
VALUES ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', '11111111-1111-1111-1111-111111111111', 'CHAIR', 'PAID', 20000.00)
ON CONFLICT DO NOTHING;
EOF

# ==========================================
# 2. BACKEND PACKAGE & ENV
# ==========================================
cat << 'EOF' > hisapamoja-nse/backend/package.json
{
  "name": "hisapamoja-backend",
  "version": "1.0.0",
  "main": "src/server.js",
  "scripts": {
    "start": "node src/server.js"
  },
  "dependencies": {
    "axios": "^1.7.7",
    "bcryptjs": "^2.4.3",
    "cors": "^2.8.5",
    "dotenv": "^16.4.5",
    "express": "^4.21.1",
    "helmet": "^8.0.0",
    "jsonwebtoken": "^9.0.2",
    "pg": "^8.13.1"
  }
}
EOF

cat << 'EOF' > hisapamoja-nse/backend/.env.example
PORT=5000
DATABASE_URL=postgresql://postgres:PASSWORD@db.PROJECT.supabase.co:5432/postgres
JWT_SECRET=change_this_to_a_long_random_secret
FRONTEND_URL=*
OTP_MODE=sandbox
MPESA_ENV=sandbox
MPESA_CONSUMER_KEY=your_daraja_consumer_key
MPESA_CONSUMER_SECRET=your_daraja_consumer_secret
MPESA_SHORTCODE=174379
MPESA_PASSKEY=bfb279f9aa9bdbcf158e97dd71a467cd2e0c893059b10f78e6b72ada1ed2c919
MPESA_CALLBACK_URL=https://onrender.com
BROKER_ENV=sandbox
BROKER_CODE=GEN_IB
EOF

# ==========================================
# 3. FRONTEND PACKAGE & CONFIG
# ==========================================
cat << 'EOF' > hisapamoja-nse/frontend/package.json
{
  "name": "hisapamoja-frontend",
  "version": "1.0.0",
  "type": "module",
  "scripts": {
    "dev": "vite",
    "build": "vite build"
  },
  "dependencies": {
    "lucide-react": "^0.460.0",
    "react": "^18.3.1",
    "react-dom": "^18.3.1",
    "recharts": "^2.13.3"
  },
  "devDependencies": {
    "@vitejs/plugin-react": "^4.3.3",
    "autoprefixer": "^10.4.20",
    "postcss": "^8.4.49",
    "tailwindcss": "^3.4.15",
    "vite": "^5.4.11"
  }
}
EOF

echo "Folder structure and base configs created in ./hisapamoja-nse!"
