#!/bin/bash
# Get blast db on NCBI according with metadata.json, and decompress them.
# Download the blast data file only When the metadata-json file is updated.
# If you want to download blast data regardless of the update date in metadata-json,
# erase the ftplog/*.json files before you run the script.

export LANG=C
# Blast databases having their own meta file.
DBNAME=("core_nt-nucl" \
"nr-prot" \
"nt-nucl" \
"nt_euk-nucl" \
"nt_prok-nucl" \
"nt_viruses-nucl" \
"nt_others-nucl" \
"16S_ribosomal_RNA-nucl" \
"18S_fungal_sequences-nucl" \
"28S_fungal_sequences-nucl" \
"LSU_eukaryote_rRNA-nucl" \
"LSU_prokaryote_rRNA-nucl" \
"SSU_eukaryote_rRNA-nucl" \
"human_genome-nucl" \
"ITS_eukaryote_sequences-nucl" \
"ITS_RefSeq_Fungi-nucl" \
"landmark-prot" \
"mouse_genome-nucl" \
"ref_euk_rep_genomes-nucl" \
"ref_prok_rep_genomes-nucl" \
"ref_viroids_rep_genomes-nucl" \
"ref_viruses_rep_genomes-nucl" \
"refseq_protein-prot" \
"refseq_rna-nucl" \
"refseq_select_prot-prot" \
"refseq_select_rna-nucl" \
"mito-nucl" \
"env_nr-prot" \
"env_nt-nucl" \
"pataa-prot" \
"patnt-nucl" \
"pdbaa-prot" \
"pdbnt-nucl" \
"tsa_nr-prot" \
"tsa_nt-nucl" \
"Betacoronavirus-nucl" \
"swissprot-prot" \
"taxdb")

# cdd_delta has no metadata. Probably update is very rare.
DBWOMETA=("cdd_delta")

MAXTRY=10
MAXDWJOBS=15
MAXDECOMPJOB=24
BASE="${HOME}/work-kosuge"
LOGDIR="${BASE}/log/getblastdb"
DBSRC="ftp://ftp.ncbi.nih.gov/blast/db"
DBSRC2="https://ftp.ncbi.nih.gov/blast/db"
DATLOC="${BASE}/ftpbldb-work"
DATLOCF="${BASE}/ftpbldb-keep"
JSONLOC="${BASE}/ftpbldb-json"
BDB="${BASE}/blastdbv5"
DBJSHR="/home/w3constshare"
DBJSHRALT="/home/ddbjshare/blast/db/v5"
NEWDAT=()

if [ ! -e ${BASE} ] ; then
echo "You need to prepare ${BASE} directory before running."
exit 1
fi
# which ascp
if [ $? -eq 1 ] ; then
echo "You need to install IBM aspera connect to your home."
exit 1
fi

mkdir -p -m 775 ${DATLOC}
mkdir -p -m 775 ${DATLOCF}
mkdir -p -m 775 ${JSONLOC}
mkdir -p -m 775 ${JSONLOC}/tmp
mkdir -p -m 775 ${BDB}
mkdir -p -m 775 ${BASE}/log
mkdir -p -m 775 ${LOGDIR}
# export PATH=${HOME}/.aspera/connect/bin:$PATH

# Download json metadata and blast data
getjsondb() {
    # curl -s -o ${JSONLOC}/${v}-metadata.json ${DBSRC2}/${v}-metadata.json
    mv -f ${JSONLOC}/tmp/${v}-metadata.json ${JSONLOC}/
    if [ "${v}" = "taxdb" ]; then
      sed -i 's@ftp://ftp.ncbi.nlm.nih.gov/blast/db//netmnt/vast01/bd/ftp_update/staging/@ftp://ftp.ncbi.nlm.nih.gov/blast/db/@' ${JSONLOC}/${v}-metadata.json
    fi
    DBN=$(cat ${JSONLOC}/${v}-metadata.json | jq -r '."dbname"')
    NEWDAT+=("$DBN")
    FNUM=$(cat ${JSONLOC}/${v}-metadata.json | jq -r '."files" | length')
    # 
    cd $DATLOC
    for i in `seq 0 $(( $FNUM - 1 ))`;do
    FURL=$(cat ${JSONLOC}/${v}-metadata.json | jq -r '."files"['$i']')
    FNAME=${FURL/ftp:\/\/ftp.ncbi.nlm.nih.gov\/blast\/db\/}
    FURL2=${FURL/ftp:/https:}
    # echo $FURL2
    # At the beginning, delete former targz,md5
    [ $i -eq 0 ] && rm -f ${DATLOC}/${FNAME%%.*}.*
    # 
    JOBNUM=$(jobs -rp | wc -l)
    while [ $JOBNUM -ge $MAXDWJOBS ]; do
      sleep 30
      JOBNUM=$(jobs -rp | wc -l)
    done
    # 
    curl -s --retry 5 -O $FURL2.md5
    if [ -e "${FNAME}.md5" ] && [ -s "${FNAME}.md5" ]; then
      CNT=1
    else
      echo "${FNAME}.md5 is broken." > ${LOGDIR}/${i}.err
      CNT=$(($MAXTRY+1))
    fi
    # Job start
    {
    #
    while [ $CNT -le $MAXTRY ]; do
      FCHK=""
      # ascp -i ~/.aspera/connect/etc/asperaweb_id_dsa.openssh -T -k1 -l800m anonftp@ftp.ncbi.nlm.nih.gov:blast/db/${FNAME} ./
      # ascp -i /opt/aspera/connect/etc/asperaweb_id_dsa.openssh -T -k1 -l400m anonftp@ftp.ncbi.nlm.nih.gov:blast/db/${FNAME} ./
      wget -q -c -T 30 -t 5 --waitretry=45 --limit-rate=10m $FURL2
      # wget -q -P ${DATLOC} -T 60 -t 3 --waitretry=30 $FURL2
      # wget -q -P ${DATLOC} -T 60 -t 3 --waitretry=30 $FURL2.md5
      FCHK=$(md5sum -c $FNAME.md5 | grep -o "OK")
      if [ "$FCHK" = "OK" ]; then
        echo "$(date +%Y%m%d-%H%M): $FNAME is good"
        CNT=$(($MAXTRY+1))
      else
        echo "#$CNT times tried, $FNAME is wrong."
        FCHK="MD5err"
        CNT=$(($CNT+1))
        echo 
        rm -f ${DATLOC}/${FNAME}
        sleep 30
      fi
    done
    if [ "${FCHK}" = "MD5err" ]; then
      echo "$FNAME is broken" > ${LOGDIR}/${i}.err
    fi
    } &
    # Job end
    # ls ${LOGDIR}/*.err
    ls ${LOGDIR}/*.err 2>/dev/null
    if [ "$?" = "0" ]; then
      echo "Stop the downloading jobs and copy the former data set."
      # Delete all running jobs
      for j in `jobs -rp`;do
        kill -KILL $j
      done
      rm -f ${DATLOC}/${FNAME%%.*}.*
      cp -av ${DATLOCF}/${FNAME%%.*}.* ${DATLOC}/
      rm -f ${LOGDIR}/*.err
      # break for
      break
    fi
    # read -p "Continue?"
    done
    # wait for finishing all jobs; seems to be deleted?
    wait
} 

decompress() {
  MAX=${MAXDECOMPJOB}
  for v in "${NEWDAT[@]}"; do
  rm -f ${BDB}/${v}.*
  # 
  if [ -e ${DATLOC}/${v}.tar.gz ];then
  {
    tar xvf ${DATLOC}/${v}.tar.gz -C ${BDB}/ --use-compress-program="pigz"
  } &
  else
  for targz in ${DATLOC}/${v}.*.tar.gz; do
    JOBNUM=$(jobs -rp | wc -l)
    while [ $JOBNUM -ge $MAX ]; do
      sleep 10
      JOBNUM=$(jobs -rp | wc -l)
    done
    {
      tar xvf ${targz} -C ${BDB}/ --use-compress-program="pigz"
    } &
  done
  fi
  done
  wait
  # The taxdb should be decompressed again at the end of the function.
  for targz in ${DATLOC}/taxdb*.tar.gz; do
  tar xvf ${targz} -C ${BDB}/ --use-compress-program="pigz"
  done
}

keepdat() {
  rsync -av --delete ${DATLOC}/ ${DATLOCF}/
}

syncdbjshare() {
  rsync -vtr --delete ${BDB}/ ${DBJSHR}/
  rsync -vtr --delete ${BDB}/ ${DBJSHRALT}/ 
}

# Main
c=0
for v in ${DBNAME[@]}; do
CHKARUYO=0
if [ -e "${JSONLOC}/${v}-metadata.json" ];then
  # echo "Aruyo!"
  FORMER=$(cat ${JSONLOC}/${v}-metadata.json | jq -r '."last-updated"')
  curl -s --retry 5 -o ${JSONLOC}/tmp/${v}-metadata.json ${DBSRC2}/${v}-metadata.json
  LATEST=$(cat ${JSONLOC}/tmp/${v}-metadata.json | jq -r '."last-updated"')
  # LATEST=$(curl -s ${DBSRC2}/${v}-metadata.json | jq -r '."last-updated"')
  # Try one more if curl is failed.
  if [ -z "$LATEST" ]; then
    sleep 10
    curl -s --retry 5 -o ${JSONLOC}/tmp/${v}-metadata.json ${DBSRC2}/${v}-metadata.json
    LATEST=$(cat ${JSONLOC}/tmp/${v}-metadata.json | jq -r '."last-updated"')
  fi
  # If curl is failed, let LATEST has blank not to start the downloading.
  [ -z "$LATEST" ] && LATEST="0000-00-00T00:00:00"
  echo $FORMER
  echo $LATEST
  if [[ "$FORMER" > "$LATEST" ]] || [[ "$FORMER" == "$LATEST" ]]; then
    echo "${v}, no need to update."
    CHKARUYO=1
  else
    # Get data
    echo "${v}, needs update."
    c=2
    getjsondb
  fi
  if [ "${v}" = "Betacoronavirus-nucl" ] || [ "${v}" = "taxdb" ]; then
    if [ ${CHKARUYO} -eq 1 ]; then
      echo "${v} is exceptinal db. The date in the metadata is ${LATEST}, but needs update."
      getjsondb
      c=4
    fi
  fi
else
  # Get data, decompress
  echo "${v}, is downloading for the first time."
  c=1
  curl -s --retry 5 -o ${JSONLOC}/tmp/${v}-metadata.json ${DBSRC2}/${v}-metadata.json
  getjsondb
fi
done

# CDD (no metadata)
cddmirror() {
  wget -o ${JSONLOC}/${v}.log -m -nd -w 10 -t 5 -P ${DATLOC} ${DBSRC2}/${v}.tar.gz.md5
  wget -m -nd -w 10 -t 5 -P ${DATLOC} ${DBSRC2}/${v}.tar.gz
  rm -f ${DATLOC}/.listing
}

for v in ${DBWOMETA[@]}; do
NEWCDD=0
echo $v
if [ ! -e ${JSONLOC}/${v}.log ]; then
  rm -f ${DATLOC}/${v}.*
  cddmirror
  NEWCDD=1
else
  cddmirror
fi
# Check md5 for cdd
CNT=1
cd ${DATLOC}
while [ "${CNT}" -le "${MAXTRY}" ]; do
  FCHK=$(md5sum -c ${v}.tar.gz.md5 | grep -o "OK")
  if [ "$FCHK" = "OK" ]; then
    echo "CDD is good."
    CNT=$(($MAXTRY+2))
  elif [ "${CNT}" -lt "${MAXTRY}" ]; then
    rm -f ${DATLOC}/${v}.*
    cddmirror
  else
    rm -f ${DATLOC}/${v}.*
    cp -av ${DATLOCF}/${v}.* ${DATLOC}/
  fi
  CNT=$(($CNT+1))
done
# Newly saved or not?
if [ $NEWCDD -eq 1 ]; then
  NEWDAT+=($v)
  c=3
elif grep -P "cdd_delta\.tar\.gz\.md5' saved" ${JSONLOC}/${v}.log >/dev/null 2>&1; then
  NEWDAT+=($v)
  c=3
else
  echo ${v} is already latest.
fi
done
# 
echo "$(date +%Y%m%d-%H%M): Downloading has been finished."
echo "$(date +%Y%m%d-%H%M): Updates are; ${NEWDAT[@]}"

# Decompress the tar.gz from ftp only when a new file has been obtained.
if [ $c -gt 0 ]; then
  decompress
fi
echo "$(date +%Y%m%d-%H%M): Decompression has been finished."

# Keep the good data
echo "-------------------------"
echo "$(date +%Y%m%d-%H%M): Started synchronization to keep the good data."
keepdat

# Sync to ddbjshare directory
echo "-------------------------"
echo "$(date +%Y%m%d-%H%M): Started synchronization to ddbjshare."
syncdbjshare

# Delete the temporal file
rm -rf ${JSONLOC}/tmp
