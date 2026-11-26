#!/bin/bash
# if any errors, then exit
set -e

###########################
# Author: Pooja Gupta

USAGE="
Purpose:
1) This is the first step in script 'VHrun_ww_seq_analysis' which sets up directory structure for 
initiating Wastewater sequencing run analysis and any downstream analysis.
2) Generate ncbi submission folder that can be directly used for uploading files to NCBI and create a csv file used for uploading into Data-flo to extract biosample and SRA metadata tables.

Usage:
bash detect_new_ww_VHrun.sh <Output folder raw_run> | tee -a detect_new_ww_VHrun.log
Last updated on Nov 23,2026
"
###########################

echo "$USAGE"

# Get the run name from the command line argument

raw_run=$1 # Sequecning Output folder name

# Check if the fastq gen step is completed for the new WW run
run_date=$(echo $raw_run | rev | cut -f 2 -d "/" | rev | cut -f 1 -d "_")
run_instrument=$(echo $raw_run | rev | cut -f 2 -d "/" | rev | cut -f 2 -d "_")
echo "${run_instrument}"
run_name="UT-$run_instrument-$run_date"

if [ ! -f "/Volumes/NGS/Output/${run_instrument}/${raw_run}/CopyComplete.txt" ]
then
    echo "$(date) : Sequencing run is not yet completed for run ${raw_run}. Exiting..."
else
  echo "$(date) : Sequencing run is completed for run ${run_name}."
fi


 # Checking to see if this run is in the output directory
    
    sample_sheet="/Volumes/NGS/Output/${run_instrument}/${raw_run}/SampleSheet.csv"

    # Checking for sample sheet, CopyComplete, and RTAComplete
    if [ -n "$sample_sheet" ]
    then
      echo "$(date) : The sample sheet for $raw_run is $sample_sheet"
    else
      echo "$(date) : FATAL : SampleSheet.csv is missing. Analysis cannot continue."
    fi

 # Checking for wastewater samples
    wastewater_check=$(grep -i wastewater $sample_sheet | head -n 1)

    # Checking to see if the analysis has already been run for wastewater samples
if [ ! -d "/Volumes/NGS_2/wastewater_sequencing/$run_name" ] && [ -n "$wastewater_check" ]
  then
      echo "$(date) : Wastewater samples were found for $run_name in $sample_sheet, proceed with wastewater analysis"

    #creating log files and set directory structure/paths for the new WW run
    mkdir /Volumes/NGS_2/wastewater_sequencing/${run_name}
    analysis_dir=/Volumes/NGS_2/wastewater_sequencing/${run_name}
    echo "$(date) : Analysis directory is $analysis_dir."
    mkdir -p /Volumes/NGS_2/wastewater_sequencing/$run_name/logs

    # Copying sample sheet from Output run directory to wastewater directory
    cp $sample_sheet $analysis_dir/${run_name}_Samplesheet.csv

    echo "$(date) : Generating list of wastewater samples from the run sample sheet. Used to fetch matching fastq files in the next step"
    # grep -i 'Wastewater' $sample_sheet | cut -f 1 -d ',' > $analysis_dir/${run_name}_wastewater_sample_list.csv

    # Getting a list of all clinical (covid and flu) samples, used to generate wastewater sample sheet
    grep -iE  'patient|covidseq|flu|influenza|RSV|measles|QiaSprint' $sample_sheet | cut -f 1 -d ',' > $analysis_dir/${run_name}_clinical_sample_list.txt

    # Getting a wastewater sample sheet
    grep -Ff $analysis_dir/${run_name}_clinical_sample_list.txt -v $sample_sheet > $analysis_dir/${run_name}_Samplesheet_ww.csv

    # Getting list of all wastewater samples. Used to fetch matching fastq files in the next steps. 
    awk -F, '/^\[Cloud_Data\]/,EOF { if ($1 != "Sample_ID" && $1 !~ /^\[/) print $1 }' \
                                            $analysis_dir/${run_name}_Samplesheet_ww.csv > $analysis_dir/tmp_ww_list_raw.txt

    # Remove any empty rows
    grep -v '^[[:space:]]*$' $analysis_dir/tmp_ww_list_raw.txt > $analysis_dir/${run_name}_wastewater_sample_list.csv

    # Set directory structure/paths for the fastq files
    mkdir -p $analysis_dir/raw_data/fastq
    # Output directory paths
    echo "$(date) : Raw fastq files will be stored in $analysis_dir/$run_name/raw_data"
    echo "$(date) : Bioinformatics analysis will be stored in $analysis_dir/analysis"


    # Getting fastq files from NextSeq Output dir
    # Fastq files directory source is $fastq_dir
    fastq_dir=/Volumes/NGS/Output/${run_instrument}/${raw_run}/Analysis/1/Data/fastq
    # Fastq files directory destination
    ww_fastq=$analysis_dir/raw_data/fastq

    echo "$(date) : Copying fastq files from $fastq_dir to $ww_fastq directory to run with viralrecon"
    find $fastq_dir -type f -name '*.fastq.gz' -print0 | grep -zf $analysis_dir/${run_name}_wastewater_sample_list.csv| grep -zviE 'patient|covidseq|flu|influenza|RSV|measles'| parallel -0 "cp {} $ww_fastq/"

    echo "$(date) : Fastq files copied successfully to $ww_fastq"

    echo "$(date) : Creating sub directories for downstream analysis"
    mkdir -p ${analysis_dir}/ncbi_submission
    mkdir -p ${analysis_dir}/analysis
    mkdir -p ${analysis_dir}/failed_samples
    mkdir -p ${analysis_dir}/results
    mkdir -p ${analysis_dir}/logs

    cd $ww_fastq

    # Samples that fail after the run are excluded from downstream analysis. This step is nececssary for running samples with viralrecon otherwise oftentimes, the pipeline fails
    echo "$(date) : Moving failed samples from raw_data directory to another directory (failed_samples) based on file size < 1MB"
    find $ww_fastq -type f -name "*.fastq.gz" -size -1M -print0 | parallel -0 mv {} $analysis_dir/failed_samples/ 

    # If there are two files (_L001 and _L002) per sample as in the case of P3 flow cell then this step is needed to merge the fastqs from two lanes

      # mkdir -p unmerged
      # Loop over unique sample base names
      # for sample in $(ls *_R1_001.fastq.gz | sed 's/_L00[0-9]_R1_001.fastq.gz//' | sort | uniq); do
          # Merge R1 files
      #    cat ${sample}_L00*_R1_001.fastq.gz > ${sample}_L001002_R1_001.fastq.gz
          # Merge R2 files
      #    cat ${sample}_L00*_R2_001.fastq.gz > ${sample}_L001002_R2_001.fastq.gz
      #    # Move original R1 and R2 lane files to unmerged
      #    for unmerged in ${sample}_L00*_R[12]_001.fastq.gz; do
      #        if [[ "$unmerged" != "${sample}_L001002_R1_001.fastq.gz" && "$unmerged" != "${sample}_L001002_R2_001.fastq.gz" ]]; then
      #            mv "$unmerged" unmerged/
      #        fi
      #    done
      # done

    # Rename fastq files for bioinformatics analysis. Also copy fastq files to NCBI submission directory and rename.
    echo "$(date) : Rename fastq files for downstream analysis and for NCBI submission"

      for file in *.fastq.gz; do
              echo "$(date) : This is a NextSeq run. Copy fastq files to NCBI submission directory ater removing Lane and Set identifiers"
              ncbi_file_name=$(echo "${file}" | sed -E 's/_S[0-9]+/-UT/') # for fastqs copied directly from Output folder
              # ncbi_file_name=$(echo "${file}" | sed -E 's/_S[0-9]+_L[0-9]+/-UT/')" #for fastqs processed via dragen

              cp "${file}" "${analysis_dir}/ncbi_submission/${ncbi_file_name}"

              echo "$(date) : Rename fastq files by removing the lane and Set identifiers and adding $run_name for downstream analysis"
              new_name=$(echo "${file}" | sed -E "s/_S[0-9]+_/-${run_name}_/") # for fastqs copied directly from Output folder
              # new_name=$(echo "${file}" | sed -E "s/_S[0-9]+_L[0-9]+_/-${run_name}_/") #for fastqs processed via dragen

              echo "$(date) : ${file} is renamed as ${new_name}"
              mv "${file}" "${new_name}"
        done

      # Remove controls from ww_fastq directory prior to downstream analysis
      echo "$(date) : Removing positive and negative control fastqs from the ww fastq directory."
      find "${ww_fastq}/" -type f -name "POS*.fastq.gz" -print0 | xargs -0 -r rm --
      find "${ww_fastq}/" -type f -name "Post*.fastq.gz" -print0 | xargs -0 -r rm --
      find "${ww_fastq}/" -type f -name "Pre*.fastq.gz" -print0 | xargs -0 -r rm --
      find "${ww_fastq}/" -type f -name "KingFisher*.fastq.gz" -print0 | xargs -0 -r rm --    

      # Remove controls from NCBI submission directory prior to submission
      echo "$(date) : Removing positive and negative control fastqs from the NCBI submission directory."
      find "${analysis_dir}/ncbi_submission/" -type f -name "POS*.fastq.gz" -print0 | xargs -0 -r rm --
      find "${analysis_dir}/ncbi_submission/" -type f -name "Post*.fastq.gz" -print0 | xargs -0 -r rm --
      find "${analysis_dir}/ncbi_submission/" -type f -name "Pre*.fastq.gz" -print0 | xargs -0 -r rm --
      find "${analysis_dir}/ncbi_submission/" -type f -name "KingFisher*.fastq.gz" -print0 | xargs -0 -r rm --

      echo "$(date) : Fastq files ready for NCBI submission. Fastq filenames have been cleaned"

      # Create a CSV file with NCBI submission ID and associated fastq file names, used later in Data-flo for creating NCBI submission template
      echo "$(date) : Create a csv file with NCBI submission ID and associated fastq file names which gets uploaded to Data-flo for generating NCBI submission templates"
        for file1 in ${analysis_dir}/ncbi_submission/*_R1_001.fastq.gz
        do
          sample_id=$(basename "$file1" _R1_001.fastq.gz)
          echo $sample_id
          file2="${file1%_R1_001.fastq.gz}_R2_001.fastq.gz"

          if [ -f "$file2" ]; then  # if the file exists
            echo "Found paired-end fastq file"
            echo "${sample_id},${file1##*/},${file2##*/}" >> ${analysis_dir}/${run_name}_ncbi_submission_info.csv
          else
            echo "Found single-end fastq file"
            echo "${sample_id},${file1##*/}," >> ${analysis_dir}/${run_name}_ncbi_submission_info.csv
          fi
        done

      echo "$(date) : Fastq files names are now cleaned. Folders and files are in place. You are now ready for downstream bioinformatics analysis and NCBI submission."   
  

else
      echo "$(date) : No new runs to be processed"
  fi
