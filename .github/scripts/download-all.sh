#!/bin/bash

# Download configuration files from a nominated URL for a nominated network

CARDANO_CONFIG_URL=$1
CARDANO_NETWORK=$2
STORED_AS=${3:-$CARDANO_NETWORK}

CARDANO_CONFIG_OVERRIDE='
  def update_genesis:
    (if has("ByronGenesisFile") then .ByronGenesisFile = "../genesis/byron.json" else . end) |
    (if has("ShelleyGenesisFile") then .ShelleyGenesisFile = "../genesis/shelley.json" else . end) |
    (if has("AlonzoGenesisFile") then .AlonzoGenesisFile = "../genesis/alonzo.json" else . end) |
    (if has("ConwayGenesisFile") then .ConwayGenesisFile = "../genesis/conway.json" else . end) |
    (if has("DijkstraGenesisFile") then .DijkstraGenesisFile = "../genesis/dijkstra.json" else . end);

  if (.Configuration? | type) == "object" and (.Configuration | has("Protocol")) then
    .Configuration.Protocol |= update_genesis
  else
    update_genesis
  end
'
DB_SYNC_CONFIG_OVERRIDE='.NodeConfigFile = "../cardano-node/config.json"'

function get_if_new() {
  FILE=$1
  OUT=$2

  ETAG_FILE=etags/$STORED_AS/${FILE%.*}.etag
  TMP=$(mktemp)
  ETAG=$([[ -f $ETAG_FILE ]] && cat $ETAG_FILE)

  curl -s -i -H "If-None-Match: $ETAG" $CARDANO_CONFIG_URL/$CARDANO_NETWORK/$FILE -o $TMP
  ETAG=$(cat $TMP | grep etag | sed "s/.*etag[^:]*: \(.*\)$/\1/")
  CODE=$(cat $TMP | grep "^HTTP" | sed "s/.*HTTP\/2 \([0-9]\{3\}\).*/\1/")

  if [[ $CODE == "304" ]]; then
    echo "ETAG matched for $FILE; nothing to do."

  elif [[ $CODE == "200" ]]; then
    echo "ETAG did not match; processing $FILE."
    mkdir -p $(dirname $ETAG_FILE) && echo $ETAG > $ETAG_FILE
    mkdir -p $(dirname $OUT)
    if [[ $FILE == "config.json" ]]; then
      cat $TMP | sed -E '1,/^\r?$/d' | jq "$CARDANO_CONFIG_OVERRIDE" > $OUT
    elif [[ $FILE == "db-sync-config.json" ]]; then
      cat $TMP | sed -E '1,/^\r?$/d' | jq "$DB_SYNC_CONFIG_OVERRIDE" > $OUT
    else
      cat $TMP | sed -E '1,/^\r?$/d' > $OUT
    fi

  elif [[ $CODE == "404" ]]; then
    echo "NOT FOUND: $FILE; ignoring"

  else
    echo "Failed to fetch $FILE."
    cat $TMP
    exit 1
  fi
}

get_if_new "topology.json" network/$STORED_AS/cardano-node/topology.json
get_if_new "checkpoints.json" network/$STORED_AS/cardano-node/checkpoints.json
get_if_new "peer-snapshot.json" network/$STORED_AS/cardano-node/peer-snapshot.json
get_if_new "config.json" network/$STORED_AS/cardano-node/config.json
get_if_new "db-sync-config.json" network/$STORED_AS/cardano-db-sync/config.json
get_if_new "submit-api-config.json" network/$STORED_AS/cardano-submit-api/config.json

get_if_new "byron-genesis.json" network/$STORED_AS/genesis/byron.json
get_if_new "shelley-genesis.json" network/$STORED_AS/genesis/shelley.json
get_if_new "alonzo-genesis.json" network/$STORED_AS/genesis/alonzo.json
get_if_new "conway-genesis.json" network/$STORED_AS/genesis/conway.json
get_if_new "dijkstra-genesis.json" network/$STORED_AS/genesis/dijkstra.json
